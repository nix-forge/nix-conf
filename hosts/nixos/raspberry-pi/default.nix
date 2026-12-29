{ inputs, modules, ... }:
let
  user = "ianmh";
in
{
  system = "aarch64-linux";
  hostName = "raspberry-pi";
  specialArgs.nixos-raspberrypi = inputs.nixos-raspberrypi;
  modules = [
    { system.primaryUser = user; }
    modules.system-primary-user
    modules.ssh
    modules.services-ssh-post-quantum
    modules.services-nginx-post-quantum
    modules.security-nix-seal-volume-unlock
    modules.cache
    modules.network-scoped-ingress
    modules.nixSeal
    modules.hardware-zram
    modules.system-journald
    modules.system-nix-daemon
    inputs.nix-homelab.nixosModules.iot
    inputs.nix-homelab.nixosModules.lanHttps
    inputs.disko.nixosModules.disko
    inputs.nixos-raspberrypi.lib.inject-overlays
    inputs.nixos-raspberrypi.nixosModules.raspberry-pi-4.base

  ];
}
