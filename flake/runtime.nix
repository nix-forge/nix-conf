_: {
  flake.overlays.runtime = import ../overlays/permanent/runtime.nix;

  perSystem =
    { myLib, pkgs, ... }:
    let
      inherit (pkgs) lib;
      writeShellApplication = myLib.writers.writeShellApplication { inherit pkgs; };
      runtime = pkgs.workstation-runtime;
      browserTestRuntime =
        { name, crossBrowser }:
        let
          inherit (pkgs.playwright-driver) components;
          engines =
            with components;
            [
              chromium
              chromium-headless-shell
            ]
            ++ lib.optionals crossBrowser [
              firefox
              webkit
            ];
          libraries =
            builtins.concatMap (engine: engine.buildInputs ++ (engine.runtimeDependencies or [ ])) engines
            # Libraries loaded by the unpatched browser bundles and their plugins.
            ++ (with pkgs; [
              glibc
              vulkan-loader
            ])
            ++ lib.optionals crossBrowser (
              with pkgs;
              [
                gdk-pixbuf
                graphene
                gtk3
                gtk4
                libpsl
                libsecret
                nghttp2
                openssl
                wayland
              ]
            );
          libraryPath = lib.concatStringsSep ":" (
            lib.unique (map (package: "${package.lib or package.out or package}/lib") libraries)
          );
          gstreamerPlugins = lib.makeSearchPath "lib/gstreamer-1.0" (
            with pkgs.gst_all_1;
            map lib.getLib [
              gst-plugins-base
              gst-plugins-good
              gst-plugins-bad
            ]
          );
        in
        writeShellApplication {
          inherit name;
          meta.description = "Run a command with a scoped NixOS browser test runtime";
          runtimeEnv = {
            NIX_LD = pkgs.stdenv.cc.bintools.dynamicLinker;
            NIX_LD_LIBRARY_PATH = libraryPath;
            # Playwright's ldd and ldconfig checks do not see the nix-ld closure.
            PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS = "1";
          }
          // lib.optionalAttrs crossBrowser {
            GIO_EXTRA_MODULES = "${lib.getLib pkgs.glib-networking}/lib/gio/modules";
            GST_PLUGIN_SYSTEM_PATH_1_0 = gstreamerPlugins;
          };
          text = ''
            case "''${1-}" in
            -h | --help)
              printf '%s\n' 'Usage: ${name} COMMAND [ARGUMENT ...]'
              exit 0
              ;;
            "")
              printf '%s\n' 'Usage: ${name} COMMAND [ARGUMENT ...]' >&2
              exit 64
              ;;
            esac
            exec -- "$@"
          '';
        };
    in
    {
      packages = {
        seed-ci-cache = writeShellApplication {
          name = "seed-ci-cache";
          text = ''
            case "$DEV_SHELL" in
            ciRust | ci | rustFuzz) ;;
            *)
              echo 'Only reviewed static tool shells can seed this cache' >&2
              exit 2
              ;;
            esac
            # The profile retains exact tool dependencies through the cache post-action's GC.
            # Do not seed application, host, private or redistribution-restricted closures.
            nix print-dev-env ".#$DEV_SHELL" --profile "$RUNNER_TEMP/cache-environment" \
              >"$RUNNER_TEMP/cache-environment.sh"
            {
              printf '### Retained %s closure\n\n' "$CACHE_SCOPE"
              nix path-info --closure-size "$RUNNER_TEMP/cache-environment"
              echo 'NAR closure size is distinct from compressed cache size.'
              echo 'The cache post-action records the actual save and transfer result.'
            } >>"$GITHUB_STEP_SUMMARY"
          '';
        };
        native-package-selection = runtime.nativePackageSelection;
        remote-realise = runtime.remoteRealise;
        mac-source = runtime.macSource;
        inherit (pkgs) nh;
        homelab-credentials = runtime.homelabCredentials;
      }
      // pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        build-linux-package = runtime.buildLinuxPackage;
      }
      //
        lib.optionalAttrs
          (lib.elem pkgs.stdenv.hostPlatform.system [
            "x86_64-linux"
            "aarch64-linux"
          ])
          {
            with-browser-test-runtime = browserTestRuntime {
              name = "with-browser-test-runtime";
              crossBrowser = true;
            };
            with-chromium-test-runtime = browserTestRuntime {
              name = "with-chromium-test-runtime";
              crossBrowser = false;
            };
          };
    };
}
