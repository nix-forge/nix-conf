{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.macos.ocrCapture;
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  package = pkgs.ocr-capture;
  inherit (package) bundleId minimumMacOS;
  bundleName = package.meta.mainDarwinApp;
  appPath = "${config.home.homeDirectory}/${config.targets.darwin.copyApps.directory}/${bundleName}";

  # Starting the executable directly would make macOS check the caller's Screen
  # Recording permission. The full path avoids other copies, and -g leaves the
  # front application active.
  open = [
    "/usr/bin/open"
    "-g"
    "-a"
    appPath
  ];
  modes = lib.filter (mode: mode.shortcut != null) (
    [
      {
        inherit (cfg) shortcut;
        command = open;
      }
    ]
    ++ lib.optional cfg.paragraphs.enable {
      inherit (cfg.paragraphs) shortcut;
      command = open ++ [ "ocr-capture:paragraphs" ];
    }
  );

  mkShortcut =
    default: action:
    lib.mkOption {
      type = lib.types.nullOr lib.types.nonEmptyStr;
      inherit default;
      description = "Shortcut that ${action}. The enabled window manager binds it. Null binds none.";
    };
in
{
  imports = [ ./application-capabilities.nix ];

  options.macos.ocrCapture = {
    enable = lib.mkEnableOption "copying the text in a selected part of the macOS screen";

    shortcut = mkShortcut "cmd-shift-7" "copies text and keeps its lines";

    paragraphs = {
      enable = lib.mkEnableOption "a second shortcut that joins wrapped lines into paragraphs";
      shortcut = mkShortcut "cmd-shift-8" "copies text as paragraphs";
    };

    bindings = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf lib.types.str);
      readOnly = true;
      default = lib.listToAttrs (map (mode: lib.nameValuePair mode.shortcut mode.command) modes);
      defaultText = lib.literalMD "the enabled shortcuts with their commands";
      description = "Commands by shortcut, for the modules of window managers.";
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        assertions = [
          (lib.hm.assertions.assertPlatform "macos.ocrCapture" pkgs lib.platforms.darwin)
          {
            assertion = !isDarwin || config.targets.darwin.copyApps.enable;
            message = "macos.ocrCapture requires a canonical copied application for macOS permission attribution.";
          }
          {
            assertion = lib.allUnique (map (mode: mode.shortcut) modes);
            message = "macos.ocrCapture.shortcut and macos.ocrCapture.paragraphs.shortcut must differ.";
          }
        ];
      }
      (lib.mkIf isDarwin {
        home.packages = [ package ];
        targets.darwin.copyApps.enable = lib.mkDefault true;
        targets.darwin.linkApps.enable = lib.mkDefault false;

        macos.applicationCapabilities.apps.ocr = {
          enable = true;
          bundle = bundleName;
          inherit bundleId;
          features.regionOCR = {
            enable = true;
            service = "screen-recording";
            minimumOS = lib.toInt (lib.versions.major minimumMacOS);
            reason = "Read the text in the part of the screen you select";
            source = "https://support.apple.com/guide/mac-help/mchld6aa7d23/mac";
            instruction = "Press the OCR shortcut, allow OCR Capture if macOS asks, then press it again, select some text and paste it.";
          };
        };

        programs.aerospace.settings.mode.main.binding = lib.mkIf config.programs.aerospace.enable (
          lib.mapAttrs (_: command: "exec-and-forget ${lib.escapeShellArgs command}") cfg.bindings
        );
      })
    ]
  );
}
