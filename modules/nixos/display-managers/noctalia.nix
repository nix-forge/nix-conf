# The login screen: `noctalia-login`, the program behind the lock screen as well, in
# the compositor and session wrapper of noctalia-greeter.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.displayManager.noctalia-login;
  greeter = config.services.displayManager.noctalia-greeter;
  json = pkgs.formats.json { };
  systemctl = lib.getExe' config.systemd.package "systemctl";
  allowsSuspend = (config.systemd.sleep.settings.Sleep.AllowSuspend or "yes") != "no";

  # The session wrapper parks the output, so name the journal here. Its own greeter
  # follows when this one cannot run: a machine without a login screen is worse.
  client = pkgs.writeShellApplication {
    name = "noctalia-login-greeter";
    text = ''
      status=0
      ${lib.getExe' config.systemd.package "systemd-cat"} --identifier=noctalia-login \
        ${lib.getExe' cfg.package "noctalia-login"} greeter \
        --config ${json.generate "login-screen.json" cfg.settings} || status=$?
      if ((status == 0)); then
        exit 0
      fi
      exec ${lib.getExe' greeter.package "noctalia-greeter"} "$@"
    '';
  };
in
{
  options.services.displayManager.noctalia-login = {
    package = lib.mkPackageOption pkgs "noctalia-compact-controls" { };

    settings = lib.mkOption {
      inherit (json) type;
      default = { };
      description = ''
        Settings of the login screen, as listed in the `login_config.h` of
        `noctalia-login`. The displays, keyboard, pointer, and idle time stay in
        {option}`services.displayManager.noctalia-greeter.settings`.
      '';
    };
  };

  config = {
    assertions = [
      {
        assertion = !(greeter.settings.auth.allow_empty_password or false);
        message = "The graphical greeter must require a nonempty password.";
      }
      {
        assertion = config.services.greetd.settings.default_session.user == "greeter";
        message = "The graphical greeter must run under the dedicated greeter account.";
      }
    ];

    services.displayManager.noctalia-greeter = {
      enable = true;
      # The login screen shows the same icons as the shell.
      package = pkgs.noctalia-greeter-personal.override {
        symbolFontInstaller = lib.getExe pkgs.noctalia-compact-controls.symbols;
      };
    };

    services.displayManager.noctalia-login.settings = {
      default_user = lib.mkIf (greeter.settings ? user.default) greeter.settings.user.default;
      default_session = lib.mkIf (greeter.settings ? session.default) greeter.settings.session.default;
      request_timeout = greeter.settings.auth.request_timeout or 60;
      state_file = "/var/lib/noctalia-greeter/login.json";
      # polkit lets the active session of the login screen run these.
      commands = {
        sleep = lib.mkIf allowsSuspend [
          systemctl
          "suspend"
        ];
        restart = [
          systemctl
          "reboot"
        ];
        restart_to_firmware = [
          systemctl
          "reboot"
          "--firmware-setup"
        ];
        shutdown = [
          systemctl
          "poweroff"
        ];
      };
    };

    # greetd fails when its greeter ends without a session, and holds the first terminal:
    # without another start there would be neither a login screen nor a prompt.
    systemd.services.greetd = {
      startLimitIntervalSec = 0;
      serviceConfig = {
        # The upstream idle type waits up to five seconds for other startup
        # jobs, to keep their messages off a text greeter.
        Type = lib.mkForce "simple";
        Restart = lib.mkForce "always";
        RestartSec = 1;
        RestartSteps = 5;
        RestartMaxDelaySec = 30;
      };
    };

    services.greetd.settings.default_session.command = lib.concatStringsSep " " [
      (lib.getExe' pkgs.coreutils "env")
      "NOCTALIA_GREETER_BIN=${lib.getExe client}"
      "XDG_DATA_DIRS=${config.services.displayManager.sessionData.desktops}/share"
      (lib.getExe' greeter.package "noctalia-greeter-session")
      (lib.escapeShellArgs greeter.extraArgs)
    ];
  };
}
