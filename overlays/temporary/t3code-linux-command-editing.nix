{ pkgs, ... }: {
  reason = "Match physical Command shortcuts on Linux while preserving terminal interrupts and the native quit confirmation.";
  upstream = "https://github.com/pingdotgg/t3code/tree/v0.1.17";
  removal = "The desktop app exposes Linux Command-style bindings for editing and confirmed quit.";
  reviewedSources = {
    "pkgs/by-name/t3/t3code" = "45d170e9fc35949ffa3585c951e3193d5550f02fcdf44d747cfebd62d0ad1ac4";
  };
  inputPath = [ "nixpkgs" ];
  packageName = "t3code";
  appliesTo = _: pkgs.stdenv.hostPlatform.isLinux;
  affectedVersions = {
    from = "0.1.17";
    until = "0.1.18";
  };

  apply =
    package:
    (package.override {
      t3code-unwrapped = package.unwrapped.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ./t3code-linux-command-editing.patch ];
      });
      t3code-resource-monitor = package.resourceMonitor;
    }).overrideAttrs
      (old: {
        passthru = old.passthru // {
          # The desktop protocol loads packaged UI assets. Keep the persistent
          # backend on the original package and preserve its provider settings.
          serverPackage = package;
        };
      });
}
