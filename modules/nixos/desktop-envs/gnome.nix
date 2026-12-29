_: {
  imports = [ ./session.nix ];

  services.xserver.enable = true;
  services.desktopManager.gnome.enable = true;

  programs.dconf.enable = true;
}
