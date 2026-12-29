{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.desktop.monitorKvm;
  package = pkgs.workstation-runtime.monitorKvm;
  # As in `monitor-kvm/src/main.rs`.
  inputs = [
    "displayport-1"
    "displayport-2"
    "hdmi-1"
    "hdmi-2"
    "usb-c"
  ];
  # A key press also restarts the idle timers, so a desktop nobody uses blanks again.
  wake = [
    (lib.getExe pkgs.wtype)
    "-k"
    "Shift_L"
  ];
in
{
  options.desktop.monitorKvm = {
    enable = lib.mkEnableOption ''
      help for an ASUS monitor's automatic KVM, which cannot reach a sleeping computer.

      The automatic mode moves the monitor's USB hub only once the selected input
      has a picture, so a keyboard on that hub cannot wake the computer. This
      service moves the hub first and then returns the monitor to its automatic
      mode. Turn that mode on in the monitor's menu and assign a USB port to each
      input there; nothing needs repeating here
    '';

    localInput = lib.mkOption {
      type = lib.types.nullOr (lib.types.enum inputs);
      default = null;
      description = ''
        The monitor input this computer uses. By default any DisplayPort input
        counts when the computer is connected through DisplayPort; an HDMI
        connection needs this setting.
      '';
    };

    monitor = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "PG32UCWM";
      description = "Model to control, as `ddcutil detect` prints it. Needed only with several monitors.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = pkgs.stdenv.hostPlatform.isLinux;
        message = "desktop.monitorKvm is supported on Linux only.";
      }
    ];

    systemd.user.services.monitor-kvm = {
      Unit = {
        Description = "Move the monitor's USB hub to a sleeping computer";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
      };
      Service = {
        Environment = [ "PATH=${lib.makeBinPath [ pkgs.ddcutil ]}" ];
        ExecStart = lib.escapeShellArgs (
          [ (lib.getExe package) ]
          ++ lib.cli.toCommandLineGNU { } {
            inherit (cfg) monitor;
            local-input = cfg.localInput;
          }
          ++ [ "--" ]
          ++ wake
        );
        Restart = "on-failure";
        RestartSec = 5;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
