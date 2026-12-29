_: {
  reason = "Rejected session-lock acquisition must dispose of GL resources before exit callbacks release the context.";
  upstream = "https://github.com/hyprwm/hyprlock";
  removal = "The selected upstream passes the rejected-lock GL lifetime witness and the complete authentication lifecycle without this repair.";
  reviewedSources = {
    "pkgs/by-name/hy/hyprlock" = "1bd670c5b1867ebf94cfcfd6162e58be7161ed11579f40316c8780b292fc33e4";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./patches/hyprlock-graphics-cleanup.patch ];
    });
}
