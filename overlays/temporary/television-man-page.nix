{ lib, ... }:
let
  # The build script derives this path from OUT_DIR, which Rust 1.100 nests one
  # directory deeper.
  previous = "/assets/tv.1";
in
{
  reason = "Rust 1.100 changed Cargo's build directory layout, so the recipe looks for Television's manual page in the wrong directory and fails to install.";
  upstream = "https://github.com/alexpasmantier/television/blob/0.15.9/build.rs";
  removal = "The unmodified recipe installs the manual page when built with Rust 1.100 or newer.";
  reviewedSources = {
    "pkgs/by-name/te/television" = "395c8850a53ff983c5a4c2057968af29f9d8401ef1a82b48e2973cfc29710f06";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      postInstall =
        if !(lib.hasInfix previous old.postInstall) then
          throw "television-man-page: the upstream install step changed; review the temporary fix"
        else
          lib.replaceStrings [ previous ] [ "/release${previous}" ] old.postInstall;
    });
}
