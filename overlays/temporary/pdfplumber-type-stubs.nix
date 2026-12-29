{ lib, ... }: {
  reason = "Nixpkgs gives the pdfplumber test phase pandas-stubs, which only its type checker needs and which nixpkgs never runs. The stubs' own test inputs include PyTables, GEOS and fakeredis, whose test suites fail or hang, so the whole Python environment cannot build.";
  upstream = "https://github.com/NixOS/nixpkgs/blob/cdaea047fcab9e534ffff5011e32872ec500665d/pkgs/development/python-modules/pdfplumber/default.nix";
  removal = "Nixpkgs drops pandas-stubs from the pdfplumber check inputs, or the unmodified pandas-stubs package builds on x86_64-linux and aarch64-darwin.";
  reviewedSources."pkgs/development/python-modules/pdfplumber" =
    "42b324e05a3c989444566b2bdb6e0c0ca48ad1b4f58bde0ddc33ee4da09b3282";
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overridePythonAttrs (old: {
      nativeCheckInputs = lib.filter (input: lib.getName input != "pandas-stubs") old.nativeCheckInputs;
    });
}
