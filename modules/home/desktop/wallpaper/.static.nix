# Static mode: Hyprpaper shows one fixed image per output.
{
  config,
  lib,
  pkgs,
}:
let
  cfg = config.desktop.wallpaper;
in
{
  xdg.configFile."hypr/hyprpaper.conf".text = lib.hm.generators.toHyprconf {
    importantPrefixes = [
      "splash"
      "ipc"
    ];
    attrs = {
      splash = false;
      ipc = "on";
      wallpaper = lib.mapAttrsToList (output: path: {
        monitor = output;
        path = toString path;
        fit_mode = cfg.fitMode;
      }) cfg.outputs;
    };
  };

  systemd.user.services.hyprpaper = {
    Unit = {
      Description = "Hyprpaper static wallpaper service";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = lib.getExe pkgs.hyprpaper;
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
