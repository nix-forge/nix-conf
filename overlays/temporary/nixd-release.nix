{ lib, pkgs, ... }:
let
  release = rec {
    version = "2.9.5";
    src = pkgs.fetchFromGitHub {
      owner = "nix-community";
      repo = "nixd";
      tag = version;
      hash = "sha256-7cq55AkDEtPomxevjrhgkjz0itKnwwcjeUAz0gI+yEY=";
    };
  };
  # The nixd repository provides all three packages, so they move together.
  packages = {
    nixf = pkgs.nixf.overrideAttrs (
      old:
      release
      // {
        # Its builtin table now includes getFlake and the other flake builtins.
        buildInputs = old.buildInputs ++ [ pkgs.nixVersions.latest.libs.nix-flake ];
      }
    );
    nixt = pkgs.nixt.overrideAttrs release;
    nixd = (pkgs.nixd.override { inherit (packages) nixf nixt; }).overrideAttrs release;
  };
in
{
  reason = "nixd 2.9.5 recognizes the flake builtins; earlier releases report valid getFlake calls as unknown.";
  upstream = "https://github.com/nix-community/nixd/issues/762";
  removal = "The shared Nixpkgs pin provides nixd 2.9.5 or newer.";
  reviewedSources = {
    "pkgs/development/tools/language-servers/nixd" =
      "d3630f26a6f13a1ae2d5bbc65da566fc73ad3e96785f763e5e8415a0195fd844";
  };
  inputPath = [ "nixpkgs" ];
  packageName = "nixd";
  appliesTo = package: lib.versionOlder package.version release.version;
  apply = package: packages.${package.pname};
}
