{
  config,
  lib,
  pkgs,
  ...
}:
{
  programs.claude-code = {
    enable = lib.mkDefault true;
    package = lib.mkDefault pkgs.claude-code;
    configDir = lib.mkDefault "${config.home.homeDirectory}/.claude";
    settings.attribution = {
      commit = "";
      pr = "";
      sessionUrl = false;
    };
    # Native desktop SSH setting; CLI worktrees keep Claude's own lifecycle.
    settings.worktree.location = lib.mkIf (config.programs.dev-worktree.enable or false) (
      lib.mkDefault "${config.programs.dev-worktree.worktreeRoot}/claude"
    );
  };
}
