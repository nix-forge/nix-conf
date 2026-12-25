{ lib, ... }: {
  reason = "The Sentry crashdump test needs Crashpad Mach ports denied by the Darwin sandbox.";
  upstream = "https://api.flakehub.com/f/pinned/DeterminateSystems/nix-src/3.24.2/01a1a784-2356-7ff3-a013-b47d4fd7ed90/source.tar.gz";
  removal = "The Sentry crashdump case passes in the strict Darwin sandbox.";
  reviewedRevision = "a50bd572e04b8824a5bd63ab76e11f30c8c98abb";
  inputPath = [
    "determinate"
    "inputs"
    "nix"
  ];
  apply =
    package:
    let
      # stdenv consumes checkInputs into the effective build dependency graph.
      functional =
        lib.findSingle (check: lib.getName check == "nix-functional-tests")
          (throw "Determinate Nix has no functional gate; review the Darwin Sentry fix")
          (throw "Determinate Nix has multiple functional gates; review the Darwin Sentry fix")
          package.buildInputs;
    in
    builtins.seq functional (
      package.override {
        nix-functional-tests = functional.overrideAttrs (old: {
          patches = (old.patches or [ ]) ++ [ ./patches/determinate-darwin-sentry-registration.patch ];
        });
      }
    );
}
