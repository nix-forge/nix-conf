{
  # Original nix-darwin compatibility generation for this installation.
  # Raising this is a migration decision, not a routine upgrade.
  system.stateVersion = 6;

  # nix-darwin defaults this to false. Link system package completions so
  # Bash users outside Home Manager receive packaged completions as well.
  programs.bash.completion.enable = true;
}
