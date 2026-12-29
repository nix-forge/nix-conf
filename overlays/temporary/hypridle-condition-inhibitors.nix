_: {
  reason = "Condition retries bypass active D-Bus inhibitors and can lock or suspend during video playback.";
  upstream = "https://github.com/hyprwm/hypridle/blob/v0.1.8/src/core/Hypridle.cpp";
  removal = "The pinned Hypridle rechecks inhibitors before retrying pending conditions and passes the retry regression.";
  evidence = [ "https://github.com/nix-forge/nix-conf/actions/runs/38318398666/job/115040557887" ];
  reviewedSources = {
    "pkgs/by-name/hy/hypridle" = "e807056f3cd479f2bc49797beac1cb75bdda5310233225c4aa91dbacb57343fc";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./patches/hypridle-condition-inhibitors.patch ];
    });
}
