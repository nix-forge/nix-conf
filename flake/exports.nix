# What the exported modules need in order to work in a flake that passes none of
# this repository's special arguments or overlays.
{
  inputs,
  myLib,
  self,
  ...
}:
let
  # A few packages exist only through this flake's overlays. Supply the missing
  # ones to our own modules instead of changing the consumer's package set.
  # Supplied packages, like self.packages, follow this flake's nixpkgs: unfree is
  # allowed and a cross consumer gets native builds.
  withModulePackages =
    pkgs:
    # overlays/default.nix sets this marker; such a package set is complete.
    if pkgs.nixconfModulePackages or false then
      pkgs
    else
      let
        inherit (pkgs.stdenv.hostPlatform) system;
        available = inputs.nixpkgs-personal.packages.${system} or { } // {
          inherit (import ../overlays/permanent/runtime.nix pkgs pkgs) workstation-runtime;
        };
        missing = removeAttrs available (builtins.attrNames (builtins.intersectAttrs available pkgs));
        # Apply the same repairs to them that the overlays would.
        repaired = import ../overlays/packages.nix {
          inherit inputs;
          pkgs = pkgs // missing;
        };
      in
      pkgs
      // builtins.mapAttrs (name: package: repaired.${name} or package) missing
      // {
        buildPackages = withModulePackages pkgs.buildPackages;
      };
in
{
  flake.overlays.default = import ../overlays { inherit inputs; };

  nixConfigFramework.publishedModuleArgs = {
    inputs = _: inputs;
    self = _: self;
    myLib = _: myLib;
    # Not args.system: a consumer's specialArg of that name may mean anything.
    system = args: args.pkgs.stdenv.hostPlatform.system;
    # Only an attached home has osConfig. The module system ignores `? null`
    # defaults, so a standalone home would otherwise recurse infinitely.
    osConfig = args: args.osConfig or null;
    pkgs = args: withModulePackages args.pkgs;
  };
}
