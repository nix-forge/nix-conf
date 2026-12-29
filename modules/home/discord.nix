{ lib, pkgs, ... }:
let
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
  mkDefaults = import ./.mk-defaults.nix lib;
in
{
  imports = [ ./macos/applications.nix ];

  macos.applications.commands.vesktop = lib.mkIf isDarwin { bundle = "Vesktop.app"; };

  programs.vesktop = {
    enable = lib.mkDefault true;
    vencord = {
      useSystem = lib.mkDefault true;
      settings = { };
    };

    settings = mkDefaults {
      discordBranch = "stable";
      tray = isLinux;
      minimizeToTray = isLinux;
      autoStartMinimized = false;
      openLinksWithElectron = false;

      hardwareAcceleration = true;
      hardwareVideoAcceleration = true;

      arRPC = false;

      enableSplashScreen = true;
      splashTheming = true;

      checkUpdates = false;
    };
  };
}
