{ lib, pkgs, ... }: {
  # Steam runs in an i686 multilib environment. Its package declares no platform
  # list, so test the architecture and keep the rest of the gaming selection
  # usable elsewhere.
  programs.steam = lib.mkIf pkgs.stdenv.hostPlatform.isx86_64 {
    enable = lib.mkDefault true;
    extraCompatPackages = [ pkgs.proton-ge-bin ];

    # Native NixOS support for common Proton repair workflows and Steam Input
    # from XWayland games under a Wayland desktop.
    protontricks.enable = lib.mkDefault true;
    extest.enable = lib.mkDefault true;

    # Adds an optional Steam Big Picture Gamescope session in the display
    # manager without changing the normal desktop session.
    gamescopeSession.enable = lib.mkDefault true;
  };
}
