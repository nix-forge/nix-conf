{ modules, inputs, ... }:
let
  user = "ianmh";
in
{
  system = "aarch64-darwin";
  hostName = (import ../../shared/local/network-topology.nix).macbook.localHostName;

  nixpkgsArgs = (import ./local/package-policy.nix { }).lib.targetPackagePolicy inputs;

  modules = with modules; [
    ## Base
    { system.primaryUser = user; }
    determinate
    flakehub-login
    nix-settings
    registry
    cache
    chromium-policies
    nixSeal

    security
    yubikey
    macos
    stylix
    fonts
    ssh
    services-ssh-post-quantum
  ];

  homes.${user} = {
    config = "${user}@macbook-pro-m4";
    user = {
      description = "IanHollow";
      shell = inputs.nixpkgs.legacyPackages.aarch64-darwin.bashInteractive;
    };
  };
}
