{ lib, ... }: {
  reason = "The Sentry crashdump test needs Crashpad Mach ports denied by the Darwin sandbox.";
  upstream = "https://api.flakehub.com/f/pinned/DeterminateSystems/nix-src/3.25.0/01a261e8-9ff1-7043-a865-d8f34f23fe08/source.tar.gz";
  removal = "The Sentry crashdump case passes in the strict Darwin sandbox.";
  evidence = [ "https://github.com/nix-forge/nix-conf/actions/runs/38327735034/job/115070216612" ];
  reviewedSources = {
    "packaging/everything.nix" = "b33b4c5acb638a017ec41527d30cdb61ba1cd83fad7c66a10ccdf630b4c008cf";
    "packaging/sentry-native.nix" = "fe172a6b9adb1058dbae8359a1e4ee5d3626a0ef4654ff9f5bccb568c4116a4e";
    "tests/functional/meson.build" = "f99030a33d7f1b5ff03664d35189c15f66a996b16255fdda1ec0c01e8a3fd4e3";
    "tests/functional/sentry.sh" = "e75faed8d9612c1e752c683801230191ddb122b99b6ce5c22a7efac0ce594469";
    "tests/functional/package.nix" = "73c142ed39be715f0c51fc41512fc7bfdb5a70f93e3f884c85c69244ada4a9bd";
  };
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
