_: {
  reason = "The native watch integration test assumes a macOS capability denied by the sandbox.";
  upstream = "https://github.com/PrismLauncher/PrismLauncher/pull/6165";
  removal = "Upstream checks the native watch prerequisite before running the integration case.";
  evidence = [
    "https://github.com/nix-forge/nix-conf/actions/runs/38322581431/job/115055022809"
    "https://github.com/nix-forge/nix-conf/actions/runs/41227385502/job/124614264423"
  ];
  reviewedSources = {
    "pkgs/by-name/pr/prismlauncher-unwrapped" =
      "738914d7e3c6d7c91982a82d9029adf1524c15bbbb6f8cf9adc9098fdda9956e";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./patches/prismlauncher-watch-test-capability.patch ];
    });
}
