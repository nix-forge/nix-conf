{ modules, root, ... }: {
  system = "x86_64-linux";
  username = "ianmh";
  homeDirectory = "/home/ianmh";
  uid = 1000;
  # nix-seal's plaintext runtime is mounted and managed by NixOS. Do not
  # expose an independent activation that cannot preserve its noswap guarantee.
  standalone = false;

  modules =
    import ../shared/workstation.nix { inherit modules root; }
    ++ (with modules; [
      home-manager-conflicts
      xdg-portal

      # Keep the workstation's command-line tools explicit rather than selecting
      # the whole `cli` directory.
      cli-ffmpeg
      cli-files
      cli-hf
      cli-images
      cli-jq
      cli-nh
      cli-openssl
      cli-pandoc
      cli-pdf
      cli-processes
      cli-ripgrep
      cli-sqlite
      cli-yq

      shells-aliases
      shells-atuin
      shells-bash
      shells-starship
      shells-carapace
      shells-eza
      shells-fzf
      shells-integration
      shells-tmux
      shells-zoxide

      wm-hyprland
      desktop
      dev-postgresql
    ]);
}
