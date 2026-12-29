{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  checkedShellText = myLib.writers.checkedShellText { inherit pkgs; };
  direnvCacheDirectory = "${config.xdg.cacheHome}/direnv";
  direnvLayoutDirectory = "${direnvCacheDirectory}/layouts";
  layoutDirectories = lib.escapeShellArgs [
    direnvCacheDirectory
    direnvLayoutDirectory
  ];
  sha256sum = lib.getExe' pkgs.coreutils "sha256sum";
in
{
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;

    # Keep reproducible layout data out of source trees. The full path hash is
    # required because nix-direnv's profile names do not identify the project.
    stdlib = checkedShellText {
      name = "direnv-stdlib";
      text = ''
        direnv_layout_dir() {
          local project_hash
          # nix-direnv sources cached profiles as shell code. Keep their
          # parents private, including after the cache has been cleared.
          ${lib.getExe' pkgs.coreutils "install"} -d -m 0700 -- ${layoutDirectories} || return
          project_hash="$(printf '%s' "$PWD" | ${sha256sum})" || return
          project_hash="''${project_hash%% *}"
          printf '%s/%s\n' ${lib.escapeShellArg direnvLayoutDirectory} "$project_hash"
        }
      '';
    };
  };
}
