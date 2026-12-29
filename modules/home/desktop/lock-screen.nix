# The lock screen that matches the login screen: `noctalia-login` in place of
# Hyprlock. `desktop.idle` decides when to lock and keeps Hyprlock as its fallback.
{
  config,
  lib,
  myLib,
  osConfig ? null,
  pkgs,
  ...
}:
let
  cfg = config.desktop.lockScreen;
  json = pkgs.formats.json { };
  hyprctl = lib.getExe' (myLib.desktop.resolveHyprlandPackage {
    inherit config pkgs osConfig;
  }) "hyprctl";
  displaysOff = myLib.writers.writeShellApplication { inherit pkgs; } {
    name = "desktop-lock-displays-off";
    runtimeInputs = [ pkgs.coreutils ];
    # Any pointer movement wakes the displays, also the one that follows the click.
    text = ''
      sleep 1
      exec ${hyprctl} dispatch 'hl.dsp.dpms({ action = "disable" })'
    '';
  };
in
{
  options.desktop.lockScreen = {
    enable = lib.mkEnableOption "the lock screen that matches Noctalia's login screen";

    package = lib.mkPackageOption pkgs "noctalia-compact-controls" { };

    settings = lib.mkOption {
      inherit (json) type;
      default = { };
      description = "Settings of `noctalia-login`, as listed in its `login_config.h`.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.desktop.idle.enable;
        message = "desktop.lockScreen requires desktop.idle.enable, which starts it.";
      }
    ];

    desktop.lockScreen.settings.commands = {
      displays_off = [ (lib.getExe displaysOff) ];
      sleep = lib.mkIf config.desktop.idle.suspendAllowed [
        (lib.getExe' pkgs.systemd "systemctl")
        "suspend"
      ];
    };

    # For tests of the shell: it names another program to check the password.
    systemd.user.services."desktop-session-lock@".Service.UnsetEnvironment = [
      "NOCTALIA_PAM_HELPER_PATH"
    ];

    desktop.idle.locker = [
      (lib.getExe' cfg.package "noctalia-login")
      "lock"
      "--config"
      "${json.generate "lock-screen.json" cfg.settings}"
    ];
  };
}
