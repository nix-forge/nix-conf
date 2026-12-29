# Rotate mode: the private directories, the awww renderer, and the services and
# timer that change the wallpaper.
{
  config,
  lib,
  pkgs,
  control,
  systemdUtils,
}:
let
  cfg = config.desktop.wallpaper;
in
{
  systemd.user = {
    services.desktop-wallpaper-directories = {
      Unit = {
        Description = "Create private desktop wallpaper directories";
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = systemdUtils.escapeSystemdExecArgs [
          (lib.getExe' pkgs.coreutils "install")
          "-d"
          "-m"
          "0700"
          "--"
          cfg.directory
          "${config.xdg.stateHome}/desktop-wallpaper"
        ];
        UMask = "0077";
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    services.awww = {
      Unit = {
        Description = "Awww Wayland wallpaper daemon";
        PartOf = [ "graphical-session.target" ];
        After = [
          "graphical-session.target"
          "desktop-wallpaper-directories.service"
        ];
        Requires = [ "desktop-wallpaper-directories.service" ];
      };
      Service = {
        # The daemon sends READY=1 after creating its IPC listener.
        Type = "notify";
        ExecStart = "${lib.getExe' pkgs.awww "awww-daemon"} --quiet --no-cache";
        # Awww still invokes its client when an assigned output changes size.
        Environment = [ "PATH=${lib.makeBinPath [ pkgs.awww ]}" ];
        # Own cache restoration here, including daemon restarts. A policy
        # error leaves the compositor background available for recovery.
        ExecStartPost = "-${control} restore";
        TimeoutStartSec = 45;
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    services.desktop-wallpaper-rotate = {
      Unit = {
        Description = "Select the next local desktop wallpaper";
        # Preference changes are explicit requests, not a restart loop.
        StartLimitIntervalSec = 0;
        PartOf = [ "graphical-session.target" ];
        After = [
          # The renderer starts after the session target. Without this
          # edge, the target implicitly orders itself after rotation
          # and creates a cycle through awww.service.
          "graphical-session.target"
          "awww.service"
          "desktop-wallpaper-directories.service"
        ];
        Requires = [
          "awww.service"
          "desktop-wallpaper-directories.service"
        ];
      };
      Service = {
        Type = "oneshot";
        ExecStart = control;
      };
    };

    services."desktop-wallpaper-reapply@" = {
      Unit = {
        Description = "Apply the current wallpaper after a display reconnects";
        PartOf = [ "graphical-session.target" ];
        After = [ "awww.service" ];
      };
      Service = {
        Type = "oneshot";
        ExecCondition = "${lib.getExe' pkgs.systemd "systemctl"} --user is-active --quiet awww.service";
        ExecStart = ''${control} reapply "%I"'';
        TimeoutStartSec = 25;
      };
    };

    timers.desktop-wallpaper-rotate = {
      Unit.Description = "Rotate the local desktop wallpaper";
      Timer = {
        OnUnitActiveSec = cfg.rotation.interval;
        OnActiveSec = cfg.rotation.interval;
        Persistent = false;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
