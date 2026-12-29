{ pkgs, ... }: {
  reason = "The macOS profile needs workspace symbols in rounded badges, a status item without a tooltip that stays on screen, and a stable signed application bundle for Accessibility.";
  upstream = "https://github.com/NixOS/nixpkgs/pull/595960";
  removal = "The shared Nixpkgs recipe packages a release after 0.9.4, ships the matching CLI, and provides a signed Rift.app that Home Manager can copy.";
  reviewedSources = {
    "pkgs/by-name/ri/rift-wm" = "c15aad6325074a6a18f9ee7569d53f19bb9556696bfd8cad48291ad7c576ee37";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      version = "0.9.4";
      src = pkgs.fetchFromGitHub {
        owner = "acsandmann";
        repo = "rift";
        tag = "v0.9.4";
        hash = "sha256-y87GZv+zRi6ILJzvZARHVOWXDVk6dt2xwcZyTZjLzYk=";
      };
      cargoHash = "sha256-N06wPm7OwESqltwoKXeQPTlbd6DHdnnWmte7nGPv0Qw=";

      cargoBuildFlags = [
        "--bin"
        "rift"
        "--bin"
        "rift-cli"
      ];
      # These tests need AppKit windows, SkyLight, live HID, or AppKit's SF Symbol images.
      cargoTestFlags = [
        "--no-fail-fast"
        "-E"
        (
          "not (binary(settings_native) | test(/^actor::reactor::/)"
          + " | test(=actor::input::tests::mask_tracks_mouse_feature_enablement)"
          + " | test(=ui::menu_bar::layout_library_tests::workspace_symbols_resolve_names_and_cache_native_images))"
        )
      ];

      nativeBuildInputs = old.nativeBuildInputs ++ [ pkgs.rcodesign ];
      postInstall = (old.postInstall or "") + ''
        install -Dm644 rift.default.toml "$out/share/doc/rift/rift.default.toml"
        install -Dm644 LICENSE "$out/share/licenses/rift-wm/LICENSE"
      '';
      postFixup = (old.postFixup or "") + ''
        bundle="$out/Applications/Rift.app"
        mkdir -p "$bundle/Contents/MacOS"
        mv "$out/bin/rift" "$bundle/Contents/MacOS/rift"
        sed "s/@VERSION@/$version/g" assets/Info.plist > "$bundle/Contents/Info.plist"
        ln -s ../Applications/Rift.app/Contents/MacOS/rift "$out/bin/rift"
        rcodesign sign "$bundle"
        rcodesign sign --binary-identifier rift-cli "$out/bin/rift-cli"
      '';
      meta = old.meta // {
        changelog = "https://github.com/acsandmann/rift/releases/tag/v0.9.4";
        mainDarwinApp = "Rift.app";
      };
    });
}
