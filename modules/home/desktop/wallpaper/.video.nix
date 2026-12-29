# Video mode: mpvpaper loops one local video.
{
  config,
  lib,
  pkgs,
  systemdUtils,
}:
let
  cfg = config.desktop.wallpaper;
in
{
  systemd.user.services.mpvpaper = {
    Unit = {
      Description = "mpvpaper animated wallpaper service";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = systemdUtils.escapeSystemdExecArgs (
        [ (lib.getExe pkgs.mpvpaper) ]
        ++ lib.optionals cfg.video.pauseWhenHidden [
          "--auto-pause"
          "--auto-mode"
          "FULL"
        ]
        ++ [
          "--mpv-options"
          "no-config no-audio loop hwdec=auto-safe profile=fast"
          cfg.video.output
          cfg.video.path
        ]
      );
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
