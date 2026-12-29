# Every registered deviation from upstream as plain data, for `just overrides`
# and the flake schema's checks.
{ inputs, lib, ... }:
let
  myLib = import ../lib { inherit lib; };
  # What upstream ships, before our repairs. An override counts as active if any
  # supported system still needs it.
  registries = map (
    system:
    import ../overlays/temporary {
      # Records are listed with the flake's lib, so a package set is evaluated
      # only when a record's `active` is read.
      inherit inputs lib;
      pkgs = import inputs.nixpkgs {
        inherit system;
        overlays = [ inputs.nixpkgs-personal.overlays.default ];
        config.allowUnfree = true;
      };
    }
  ) (import ./supported-systems.nix);
  uses = myLib.overrides.findUses {
    root = ../.;
    directories = [
      "flake"
      "homes"
      "hosts"
      "modules"
      "overlays"
    ];
  };
in
{
  flake.overrides = lib.mapAttrs (
    name: entry:
    entry
    // {
      active = lib.any (registry: registry.inventory.${name}.active) registries;
      usedIn = uses.${name} or [ ];
    }
  ) (lib.head registries).inventory;
}
