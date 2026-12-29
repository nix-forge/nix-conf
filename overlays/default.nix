{ inputs }:
inputs.nixpkgs.lib.composeManyExtensions [
  (import ./permanent/runtime.nix)
  (import ./permanent/personal.nix { inherit inputs; })
  (import ./permanent/determinate.nix { inherit inputs; })
  (
    _final: prev:
    import ./packages.nix {
      inherit inputs;
      pkgs = prev;
    }
  )
  # Lets exported modules skip supplying packages themselves (flake/exports.nix).
  (_final: _prev: { nixconfModulePackages = true; })
]
