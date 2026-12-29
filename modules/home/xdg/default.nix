{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  inherit (config.home) homeDirectory;
in
{
  imports = [ ./directory-bookmarks.nix ];

  xdg = {
    enable = lib.mkDefault true;

    userDirs = {
      enable = lib.mkDefault true;
      # Preserve the behavior from the original Home Manager generation.
      # This explicit value avoids an implicit compatibility default changing
      # on a future Home Manager upgrade.
      setSessionVariables = lib.mkDefault true;
      createDirectories = lib.mkDefault true;
      # PROJECTS is a standard Home Manager user directory on both targets.
      # Keep source checkouts in Developer and other projects in Projects.
      projects = lib.mkDefault "${homeDirectory}/Projects";
      extraConfig = {
        DEVELOPER = lib.mkDefault "${homeDirectory}/Developer";
        SCREENSHOTS = lib.mkDefault "${config.xdg.userDirs.pictures}/Screenshots";
      };
      videos = lib.mkIf isDarwin (lib.mkDefault "${homeDirectory}/Movies");
      templates = lib.mkIf isDarwin (lib.mkDefault null);
    };
  };

  home.preferXdgDirectories = lib.mkDefault config.xdg.enable;

  # Preserve the pre-26.05 Zsh layout explicitly.  Moving this to XDG is a
  # separate migration because it changes where interactive shell files live.
  programs.zsh.dotDir = lib.mkDefault config.home.homeDirectory;
}
