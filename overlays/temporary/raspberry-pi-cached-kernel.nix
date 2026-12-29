_: {
  reason = "The vendor's cached kernel lacks the buildDTBs and target attributes that the NixOS boot and device-tree modules read.";
  upstream = "https://github.com/nvmd/nixos-raspberrypi";
  removal = "The vendor kernel has both attributes: `nix eval .#nixosConfigurations.raspberry-pi.config.boot.kernelPackages.kernel --apply 'k: k ? buildDTBs && k ? target'` is true.";
  # The vendor builds this kernel from its own locked nixpkgs, so any update of
  # the input can bring the attributes.
  reviewedRevision = "7920be4944456464b22fb8ce6c387a346b3047e5";
  inputPath = [ "nixos-raspberrypi" ];
}
