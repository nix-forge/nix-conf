{
  config,
  inputs,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  checkedShellText = myLib.writers.checkedShellText { inherit pkgs; };
  writeBashTemplate = myLib.writers.writeBashTemplate { inherit pkgs; };
  cfg = config.programs.helium;
  inherit (config.programs.browserSuite.chromium) extensionUpdateUrl heliumExtensions;
  shortcuts = import ../shared/.bitwarden-shortcuts.nix { inherit lib pkgs; };
  bitwardenAutofill = shortcuts.chromiumProfile {
    inherit (cfg) profileDirectory;
    processName = "Helium";
    platform = "mac";
    chord = shortcuts.mac;
    extension = heliumExtensions.bitwarden;
  };
  extensionIds = builtins.attrValues heliumExtensions;
  inherit (pkgs.stdenv.hostPlatform) isLinux isDarwin system;
  defaultPackage = inputs.helium-browser.packages.${system}.default;
  vendorAppName = cfg.package.meta.mainDarwinApp or "Helium.app";
  vendorApp = lib.getDarwinApp' cfg.package vendorAppName;
  chromiumVersion = cfg.package.chromiumVersion or defaultPackage.chromiumVersion;
  querySeparator = if lib.hasInfix "?" extensionUpdateUrl then "&" else "?";
  nativeExtensionUpdateUrl = "${extensionUpdateUrl}${querySeparator}prodversion=${chromiumVersion}";

  # Helium stores its UI preferences in the Chromium profile. Seed these once
  # before the browser starts, so later changes made in Helium's Settings UI
  # remain user-controlled.
  darwinHeliumPreferenceDefaults = pkgs.workstation-runtime.heliumPreferenceDefaults;

  darwinHeliumPreferenceHook = writeBashTemplate {
    name = "helium-preference-hook";
    text = ''
      #!@bash@
      # shellcheck shell=bash
      # An existing browser owns the profile and can rewrite it at shutdown.
      /usr/bin/pgrep -u "''${EUID}" -x Helium >/dev/null || case $? in
        1) @defaults@ @defaultsFile@ @preferencesPath@ || printf '%s\n' 'Could not apply Helium preference defaults.' >&2 ;;
        *) printf '%s\n' 'Could not determine whether Helium is running. Skipping preference defaults.' >&2 ;;
      esac
      @bitwardenShortcut@
    '';
    replacements = {
      bash = lib.getExe pkgs.bash;
      defaults = lib.getExe darwinHeliumPreferenceDefaults;
      defaultsFile = pkgs.writeText "helium-preference-defaults.json" (
        builtins.toJSON {
          values = cfg.preferenceDefaults;
          remove = cfg.preferenceDefaultsRemovals;
        }
      );
      preferencesPath = lib.escapeShellArg "${cfg.profileDirectory}/Preferences";
      bitwardenShortcut = lib.optionalString (heliumExtensions ? bitwarden) ''
        ${lib.getExe bitwardenAutofill} || printf '%s\n' 'Could not set the Helium Bitwarden shortcut.' >&2
      '';
    };
  };

  # Finder and Dock launches must select Helium Launcher.app for flags and defaults.
  # Direct launches of the unchanged vendor Helium.app retain vendor behavior.
  # Disable app updates for the Nix-managed launch while leaving other update
  # services available. Keep this argument outside the signed vendor bundle.
  darwinLauncher = writeBashTemplate {
    name = "helium";
    text = ''
      #!@bash@
      # shellcheck shell=bash
      # shellcheck source=/dev/null
      source @preferenceHook@
      exec @browser@ --custom-update-server-url=about:blank @flags@ "$@"
    '';
    dir = "bin";
    replacements = {
      bash = lib.getExe pkgs.bash;
      preferenceHook = darwinHeliumPreferenceHook;
      browser = lib.getExe cfg.package;
      flags = lib.escapeShellArgs cfg.flags;
    };
  };
  darwinLauncherApp = pkgs.stdenv.mkDerivation {
    pname = "helium-launcher";
    version = cfg.package.version;
    src = ./scripts/launcher.swift;
    dontUnpack = true;
    strictDeps = true;
    nativeBuildInputs = [
      pkgs.swift
      pkgs.rcodesign
    ];
    buildPhase = checkedShellText {
      name = "build-helium-launcher";
      text = ''
        # Nix supplies the immutable Swift source and builder hooks.
        # shellcheck disable=SC2154
        runHook preBuild
        swiftc -target ${pkgs.stdenv.hostPlatform.swift.triple} -swift-version ${lib.versions.major pkgs.swift.version} -O "$src" -o helium-launcher
        runHook postBuild
      '';
    };
    installPhase = checkedShellText {
      name = "install-helium-launcher";
      text =
        myLib.templates.renderText
          {
            name = "install-launcher.sh";
            text = ''
              # shellcheck shell=bash
              # shellcheck disable=SC2154
              runHook preInstall
              app="$out/Applications/Helium Launcher.app"
              mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
              cp helium-launcher "$app/Contents/MacOS/helium-launcher"
              cp @launcherPlist@ "$app/Contents/Info.plist"
              printf '%s\n' @launcherExecutable@ >"$app/Contents/Resources/launcher.txt"
              if [ -f "@vendorApp@/Contents/Resources/app.icns" ]; then
                cp "@vendorApp@/Contents/Resources/app.icns" "$app/Contents/Resources/app.icns"
              fi
              runHook postInstall
            '';
          }
          {
            launcherPlist = ./scripts/launcher.plist;
            launcherExecutable = lib.escapeShellArg (lib.getExe darwinLauncher);
            inherit vendorApp;
          };
    };
    postFixup = checkedShellText {
      name = "seal-helium-launcher";
      text = ''
        # Seal only our helper after Mach-O fixups, preserving the vendor signature.
        # shellcheck disable=SC2154
        rcodesign sign "$out/Applications/Helium Launcher.app"
      '';
    };
  };
  darwinPackageWithFlags =
    (pkgs.linkFarm "helium-with-launcher-${cfg.package.version}" {
      "Applications/${vendorAppName}" = vendorApp;
      "Applications/Helium Launcher.app" = "${darwinLauncherApp}/Applications/Helium Launcher.app";
      "bin/helium" = lib.getExe darwinLauncher;
    }).overrideAttrs
      (_: {
        inherit (cfg.package) version;
        passthru = {
          vendor = cfg.package;
          launcher = darwinLauncherApp;
        };
        meta = cfg.package.meta // {
          mainDarwinApp = "Helium Launcher.app";
        };
      });

in
{
  imports = [
    inputs.helium-browser.homeModules.default
    ../shared
    ./.flags.nix
  ];

  options.programs.helium = {
    enable = lib.mkEnableOption "Helium Browser";

    package = lib.mkOption {
      type = lib.types.package;
      default = defaultPackage;
      defaultText = lib.literalExpression "inputs.helium-browser.packages.\${system}.default";
      description = "The Helium package to use.";
    };

    flags = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [
        "--no-first-run"
        "--no-default-browser-check"
      ];
      description = "Additional command-line flags passed to Helium.";
    };

    policies = lib.mkOption {
      type = lib.types.attrs;
      default = { };
      description = "Linux: user-level managed policies written to the Helium configuration directory.";
    };

    profileDirectory = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/Library/Application Support/net.imput.helium/Default";
      description = "macOS: Helium profile receiving initial preferences. Its parent must be a user-data directory inside home.homeDirectory. Match custom profile or user-data-directory flags.";
    };
    preferenceDefaultsRemovals = lib.mkOption {
      type = lib.types.listOf (lib.types.listOf lib.types.str);
      default = [ ];
      description = "macOS: preference key paths removed when initial defaults change. Other application settings remain untouched.";
    };
    preferenceDefaults = lib.mkOption {
      type = lib.types.attrsOf (pkgs.formats.json { }).type;
      default = { };
      description = "macOS: initial profile preference leaves. Applied once per changed declaration; later UI changes persist between launches. Undeclared settings are preserved.";
    };
  };

  config = lib.mkMerge [
    { programs.helium.enable = lib.mkDefault true; }
    (lib.mkIf cfg.enable { programs.helium-browser.enable = true; })
    (lib.mkIf (isLinux && cfg.enable) {
      programs.helium-browser = {
        inherit (cfg) package;
        commandLineArgs = cfg.flags;
        profiles.default = {
          preferenceMode = "seed";
          settings.helium.browser.custom_accelerators = {
            # IDC_COPY_OR_INSPECT_SHORTCUT copies the URL by default.
            "34080".added = [ "Shift+Meta+KeyC" ];
            # IDC_EXIT has no default key in Helium on Linux.
            "34031".added = [ "Meta+KeyQ" ];
          };
        };
      };
      xdg.configFile = lib.mkIf (cfg.policies != { }) {
        "helium/policies/managed/nixos.json".text = builtins.toJSON cfg.policies;
      };
    })
    (lib.mkIf (isDarwin && cfg.enable) {
      home.activation.configureHeliumBitwardenShortcut = lib.mkIf (heliumExtensions ? bitwarden) (
        lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          run ${lib.getExe bitwardenAutofill} || printf '%s\n' 'Could not set the Helium Bitwarden shortcut.' >&2
        ''
      );
      programs.helium-browser = {
        # Keep the signed vendor and helper apps supplied by the bundle below.
        package = null;
        configDirectory = dirOf cfg.profileDirectory;
        # The launcher seeds this profile and migrates obsolete shortcut keys.
        profiles = { };
        # Helium manages downloads and updates after the user approves each extension.
        extensions = map (id: {
          inherit id;
          updateUrl = nativeExtensionUpdateUrl;
        }) extensionIds;
      };
      assertions = [
        {
          assertion = lib.all (
            profile: "${config.programs.helium-browser.configDirectory}/${profile.path}" != cfg.profileDirectory
          ) (lib.attrValues config.programs.helium-browser.profiles);
          message = "The Helium launcher and upstream module must own different profile directories.";
        }
        {
          assertion = lib.all (path: path != [ ]) cfg.preferenceDefaultsRemovals;
          message = "programs.helium.preferenceDefaultsRemovals requires nonempty key paths.";
        }
        {
          assertion = lib.hasPrefix "/" cfg.profileDirectory;
          message = "programs.helium.profileDirectory must be absolute.";
        }
        {
          assertion = !(cfg.preferenceDefaults ? helium) || builtins.isAttrs cfg.preferenceDefaults.helium;
          message = "programs.helium.preferenceDefaults.helium must be an attribute set; the profile stores its revision there.";
        }
      ];
      home.packages = [ darwinPackageWithFlags ];
    })
  ];
}
