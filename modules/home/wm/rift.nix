{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.rift;
  format = pkgs.formats.toml { };
  configurationFile = format.generate "rift-config.toml" cfg.settings;
  applicationPath = "${config.home.homeDirectory}/${config.targets.darwin.copyApps.directory}/Rift.app";
  ocr = config.macos.ocrCapture;
  modifiers = {
    cmd = "Meta";
    alt = "Alt";
    ctrl = "Ctrl";
    shift = "Shift";
  };
  riftShortcut =
    shortcut:
    lib.concatMapStringsSep " + " (key: modifiers.${key} or (lib.toUpper key)) (
      lib.splitString "-" shortcut
    );
in
{
  imports = [
    ../macos/application-capabilities.nix
    ../macos/applications.nix
    ../macos/ocr-capture.nix
  ];

  options.programs.rift = {
    enable = lib.mkEnableOption "Rift window management";
    package = lib.mkPackageOption pkgs "rift-wm" {
      extraDescription = "The package must include Rift.app and its matching IPC CLI.";
    };
    startAtLogin = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Manage one Rift instance through Home Manager's LaunchAgent. Do not also install Rift's native or Homebrew service.";
    };
    settings = lib.mkOption {
      inherit (format) type;
      default = { };
      description = "Declarative Rift TOML configuration, including its built-in key bindings. The native Settings UI must not write this store-backed file.";
    };
    applicationPath = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = applicationPath;
      description = "Stable copied bundle used by launchd and macOS Accessibility.";
    };
    configurationFile = lib.mkOption {
      type = lib.types.path;
      readOnly = true;
      default = configurationFile;
      description = "Generated configuration used by the managed service.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      (lib.hm.assertions.assertPlatform "programs.rift" pkgs lib.platforms.darwin)
      {
        assertion = !(config.programs.aerospace.enable or false);
        message = "Rift and AeroSpace must not manage windows and shortcuts at the same time.";
      }
      {
        assertion = config.targets.darwin.copyApps.enable;
        message = "Rift requires targets.darwin.copyApps.enable for its stable application identity.";
      }
    ];
    home.packages = [ cfg.package ];
    targets.darwin.copyApps.enable = lib.mkDefault true;
    targets.darwin.linkApps.enable = lib.mkDefault false;
    xdg.configFile."rift/config.toml".source = configurationFile;
    programs.rift.settings = {
      settings = {
        default_disable = lib.mkDefault false;
        hot_reload = lib.mkDefault true;
        ui.mission_control = {
          enabled = lib.mkDefault false;
          window_previews = lib.mkDefault false;
        };
      };
      keys = lib.mkMerge [
        (lib.mkDefault { })
        (lib.mkIf ocr.enable (
          lib.mapAttrs' (
            shortcut: exec: lib.nameValuePair (riftShortcut shortcut) { inherit exec; }
          ) ocr.bindings
        ))
      ];
    };
    home.activation.waitForCopiedRift = lib.mkIf cfg.startAtLogin (
      lib.hm.dag.entryBetween [ "setupLaunchAgents" ] [ "copyApps" ] ''
        run mkdir -p ${lib.escapeShellArg "${config.home.homeDirectory}/Library/Logs"}
        run /bin/wait4path ${lib.escapeShellArg applicationPath}
      ''
    );
    launchd.agents.rift = lib.mkIf cfg.startAtLogin {
      enable = true;
      config = {
        ProgramArguments = [
          "${applicationPath}/Contents/MacOS/rift"
          "--config"
          "${config.xdg.configHome}/rift/config.toml"
        ];
        # The executable's stable copied path does not change on upgrades.
        # Bind the agent identity to the package so HM restarts it on replacement.
        EnvironmentVariables.RIFT_PACKAGE_PATH = toString cfg.package;
        RunAtLoad = true;
        KeepAlive.SuccessfulExit = false;
        ThrottleInterval = 5;
        ProcessType = "Interactive";
        LimitLoadToSessionType = "Aqua";
        StandardOutPath = "${config.home.homeDirectory}/Library/Logs/rift.log";
        StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/rift.err.log";
      };
    };

    macos.applicationCapabilities.apps.rift = {
      enable = true;
      bundle = "Rift.app";
      bundleId = "git.acsandmann.rift";
      features.windowManagement = {
        enable = true;
        service = "accessibility";
        reason = "Manage windows and workspaces using Rift";
        source = "https://github.com/acsandmann/rift/blob/fd24f9a0d2c315887ee5b3c3a880755cd53ab4d8/src/sys/accessibility.rs";
        instruction = "Move and focus a harmless window using Rift's configured shortcuts.";
      };
    };
  };
}
