{ config, ... }:
let
  dirs = config.xdg.userDirs;
in
{
  macos = {
    commandProfile = "native-first";

    finderFavorites = {
      enable = true;
      entries = [
        "/Applications"
        dirs.desktop
        dirs.documents
        dirs.download
        dirs.music
        dirs.pictures
        dirs.projects
        dirs.publicShare
        dirs.videos
        dirs.extraConfig.DEVELOPER
        dirs.extraConfig.SCREENSHOTS
        dirs.extraConfig.WORKTREES
      ];
    };
  };
}
