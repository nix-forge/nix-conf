{ lib, ... }: {
  imports = [ ../../shared/local/git.nix ];
  # Each worktree can start its own resident Git watcher. Large durable
  # checkouts can opt in with their repository-local Git configuration.
  programs.git.settings.core.fsmonitor = lib.mkForce false;
}
