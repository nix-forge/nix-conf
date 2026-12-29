{ lib, pkgs, ... }: {
  reason = "Azure CLI dependencies need hermetic, deterministic Darwin tests.";
  upstream = "https://github.com/NixOS/nixpkgs/tree/b3cff76391a4867236cc135b69a928d873b9f6d0/pkgs/by-name/az/azure-cli";
  removal = "The selected Azure CLI dependencies permit local networking where needed and their HTTPX2 timeout fixture has deterministic teardown on Darwin.";
  evidence = [ "https://github.com/nix-forge/nix-conf/actions/runs/41240432860/job/124653014334" ];
  reviewedSources = {
    "pkgs/by-name/az/azure-cli" = "72f6d7dc4b1639dc6065379505cf64ed688f639c2ff00d3746738ef1a606ae2e";
    "pkgs/development/python-modules/fastapi" =
      "24d0ca8060fe9f259406b6f9edca97a0830d13f221b40c8bd74e6b4fd3118ab6";
    "pkgs/development/python-modules/httpx2" =
      "69a17caf2b30f506f7c0f5b09b0bc35fe8de4afe4e6e02a854156d04afb87367";
    "pkgs/development/python-modules/opentelemetry-instrumentation-requests" =
      "805b52a3f1e10b035e9b0634f06729117dff921300fed4d8b44f37cc8493c5ec";
    "pkgs/development/python-modules/sshtunnel" =
      "e4eafcac2800f4ee2e03b0fed962f4f17a103708fd67f7f7581abe6eaebfb91c";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    let
      fixPython =
        _: previous:
        (lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
          # sshtunnel's upstream tests bind and connect real loopback SSH sockets.
          # Like Paramiko's recipe, retain the sandbox and grant only local networking.
          # https://github.com/pahaz/sshtunnel/blob/0.4.0/tests/test_forwarder.py
          sshtunnel = previous.sshtunnel.overridePythonAttrs { __darwinAllowLocalNetworking = true; };
          # The telemetry tests export to a real loopback OTLP collector.
          fastapi = previous.fastapi.overridePythonAttrs { __darwinAllowLocalNetworking = true; };
          # The Requests integration tests start a real loopback HTTP server.
          opentelemetry-instrumentation-requests =
            previous.opentelemetry-instrumentation-requests.overridePythonAttrs
              { __darwinAllowLocalNetworking = true; };
          # Keep the mock connection open until close() instead of racing a
          # 0.1-second receive timeout against EOF after a 0.2-second sleep.
          # https://github.com/pydantic/httpx2/blob/v2.13.1/tests/httpx2/websockets/test_api.py
          httpx2 = previous.httpx2.overridePythonAttrs (old: {
            patches = (old.patches or [ ]) ++ [ ./patches/httpx2-timeout-fixture.patch ];
          });
        });
      repaired = package.override (arguments: {
        # withExtensions closes over this argument; retain the repair there too.
        azure-cli = repaired;
        callPackage =
          path: args:
          # Compose at the interpreter call: callPackage wraps the returned
          # interpreter's override with the recipe's own arguments.
          arguments.callPackage path (
            args
            // lib.optionalAttrs (baseNameOf path == "python-packages.nix") {
              python3 = args.python3 // {
                override =
                  overrides:
                  args.python3.override (
                    overrides // { packageOverrides = lib.composeExtensions overrides.packageOverrides fixPython; }
                  );
              };
            }
          );
      });
    in
    repaired;
}
