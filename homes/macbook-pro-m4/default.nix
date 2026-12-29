{ modules, root, ... }: {
  system = "aarch64-darwin";
  username = "ianmh";
  homeDirectory = "/Users/ianmh";
  uid = 501;
  # nix-seal's plaintext runtime is mounted and managed by nix-darwin. Do not
  # expose an independent activation that would fall back to persistent cache
  # storage in the user profile.
  standalone = false;

  modules =
    import ../shared/workstation.nix { inherit modules root; }
    ++ (with modules; [
      macos
      macos-classic-mouse-scroll
      macos-quiet-indicator
      cli
      shells
      wm-rift
      stylix-targets-firefox

      actual
      vorssaint
      microsoft-teams
      notion
      wootility
      steam-darwin
    ]);
}
