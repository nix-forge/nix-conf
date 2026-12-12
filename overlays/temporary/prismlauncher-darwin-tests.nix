_: {
  reason = "The native watch integration test assumes a macOS capability denied by the sandbox.";
  upstream = "https://github.com/PrismLauncher/PrismLauncher/pull/6165";
  removal = "Upstream checks the native watch prerequisite before running the integration case.";
  reviewedRevision = "c555305170f8bdcc9d420912c04cdf3d6d61d08c";
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./patches/prismlauncher-watch-test-capability.patch ];
    });
}
