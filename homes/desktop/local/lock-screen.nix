{ config, ... }: {
  desktop.lockScreen = {
    enable = true;
    # The build that already runs as the shell.
    inherit (config.programs.noctalia) package;
    settings = {
      materials = config.lib.liquidGlass.login;
      # The wallpaper policy names the current picture in this file.
      wallpaper_file = "${config.xdg.stateHome}/desktop-wallpaper/current";
    };
  };
}
