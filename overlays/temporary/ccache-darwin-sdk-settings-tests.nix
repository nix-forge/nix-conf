{ pkgs, ... }: {
  reason = "Clang 23 lists the SDK's SDKSettings.json in dependency files on Darwin, which three ccache test suites do not expect.";
  upstream = "https://github.com/ccache/ccache/issues/1834";
  removal = "The base, direct and hardlink suites of the selected ccache pass with the Darwin stdenv's clang.";
  reviewedSources = {
    "pkgs/by-name/cc/ccache" = "413543301274abd8072fac485c1f7cedca62b2b66181fed2fced7013e75deedc";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [
        # Homebrew's adaptation matches the same dependencies as patterns.
        (pkgs.fetchurl {
          name = "ccache-sdk-settings-tests.patch";
          url = "https://raw.githubusercontent.com/Homebrew/homebrew-core/59fb836d7f251ac717afa8e6d051513d8db93720/Patches/ccache/fix-tests-xcode27.diff";
          hash = "sha256-EaNRtNBmBbiWLyfhEjL0TQnnz56vHULbXGtiYlM0FBE=";
        })
      ];
    });
}
