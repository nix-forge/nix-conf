{
  lib,
  inputs,
  pkgs,
  ...
}:
let
  fixes = import ../../../../overlays/temporary { inherit inputs pkgs; };
in
{
  nixpkgs.overlays = [
    inputs.nixpkgs-personal.overlays.default
    inputs.self.overlays.runtime
  ];
  nix.caches.raspberry-pi.enable = true;
  # The U-Boot boot path installs device trees from the vendor firmware.
  # The vendor's cached kernel does not expose Nixpkgs' buildDTBs flag.
  hardware.deviceTree.enable = fixes.apply "raspberry-pi-cached-kernel" false;
  # The same cached kernel stores its boot image as Image but does not
  # expose the target attribute expected by the newer NixOS module.
  system.boot.loader.kernelFile = lib.mkForce (fixes.apply "raspberry-pi-cached-kernel" "Image");

  # The Mac's Nix store can rename ncurses' "l" directory to avoid colliding
  # with "L". Keep the same terminal entry at its standard initrd path.
  boot.initrd.systemd.contents."/etc/terminfo/l/linux".source = lib.mkForce (
    fixes.apply "raspberry-pi-initrd-terminfo" (
      pkgs.runCommand "raspberry-pi-initrd-linux-terminfo" { } ''
        entry="$(find ${pkgs.ncurses}/share/terminfo -mindepth 2 -maxdepth 2 -name linux -print -quit)"
        test -n "$entry"
        install -m 0644 "$entry" "$out"
      ''
    )
  );
}
