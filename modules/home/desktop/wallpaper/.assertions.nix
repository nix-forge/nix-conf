# Settings that the modes and their integrations cannot satisfy.
{
  config,
  lib,
  isLinux,
}:
let
  cfg = config.desktop.wallpaper;
in
{
  assertions = [
    {
      assertion = isLinux;
      message = "desktop.wallpaper is supported on Linux only.";
    }
    {
      assertion = cfg.mode != "static" || cfg.outputs != { };
      message = "desktop.wallpaper static mode requires at least one output-to-image mapping.";
    }
    {
      assertion = lib.hasPrefix "/" cfg.directory;
      message = "desktop.wallpaper.directory must be an absolute path.";
    }
    {
      assertion = cfg.mode != "video" || cfg.video.path != null;
      message = "desktop.wallpaper video mode requires desktop.wallpaper.video.path.";
    }
    {
      assertion = !cfg.motion.enable || (cfg.mode == "rotate" && (config.desktop.idle.enable or false));
      message = "Wallpaper motion scenes require rotate mode and the desktop idle integration.";
    }
    {
      assertion =
        !(lib.any (connection: connection.enable) (lib.attrValues cfg.connections)) || cfg.mode == "rotate";
      message = "Wallpaper connections require rotate mode.";
    }
  ];
}
