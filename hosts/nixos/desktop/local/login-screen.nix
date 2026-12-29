# What the login screen takes from the desktop behind it: the glass and the wallpaper.
{ config, ... }:
let
  user = config.system.primaryUser;
  home = config.home-manager.users.${user};
  picture = home.desktop.wallpaper.loginPicture;
in
{
  services.displayManager.noctalia-login.settings = {
    materials = home.lib.liquidGlass.login;
    # Plain black until the first session has left a picture.
    wallpaper = picture;
  };

  # The user's session writes the picture; the greeter's group may only read it.
  systemd.tmpfiles.settings."10-login-wallpaper".${dirOf picture}.d = {
    inherit user;
    inherit (config.users.users.greeter) group;
    mode = "2750";
  };
}
