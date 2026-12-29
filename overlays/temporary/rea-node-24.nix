{ pkgs, ... }: {
  reason = "Node.js 26 removed the TypeScript transform mode that REA's build scripts use, so the package does not build with the default Node.js of nixpkgs.";
  upstream = "https://github.com/NixOS/nixpkgs/pull/607619";
  removal = "The nixpkgs input includes the upstream change, which builds REA with Node.js 24.";
  reviewedSources."pkgs/by-name/re/rea" =
    "f552716840a6005e7392fcd2aa025c516bbf5e1f3dafd55b28cc4433ee4d2269";
  inputPath = [ "nixpkgs" ];
  apply = package: package.override { nodejs = pkgs.nodejs_24; };
}
