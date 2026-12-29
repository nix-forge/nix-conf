{ inputs, ... }: {
  perSystem = { pkgs, ... }: {
    packages.desktop-nixos-anywhere =
      (import ../../../../overlays/temporary { inherit inputs pkgs; }).apply
        "nixos-anywhere-ssh-host-check"
        pkgs.nixos-anywhere;
  };
}
