{ inputs }:
_final: prev:
let
  inherit (prev.stdenv.hostPlatform) system;
  nixSource = inputs.determinate.inputs.nix;
  upstream = nixSource.packages.${system}.default;
  temporary = import ../temporary {
    inherit inputs;
    pkgs = prev;
  };
  # Repair the dependency inside the scope upstream built its package from, so
  # every other input of the package is upstream's by construction.
  scoped = upstream.overrideScope (
    finalScope: _previousScope:
    let
      # The package set that owns the scope. Dependencies live in a scope of
      # their own, which the component scope does not expose as an attribute.
      owningPkgs = (finalScope.callPackage ({ pkgs }: { inherit pkgs; }) { }).pkgs;
      owningTemporary = import ../temporary {
        inherit inputs;
        pkgs = owningPkgs;
      };
    in
    {
      libgit2 = owningTemporary.apply "determinate-libgit2-trailing-slash" owningPkgs.nixDependencies2.libgit2;
    }
  );
in
{
  nix =
    if prev.stdenv.hostPlatform.isDarwin then
      temporary.apply "determinate-darwin-tests" scoped
    else
      scoped;
}
