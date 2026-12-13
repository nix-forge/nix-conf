_: {
  reason = "Rejected session-lock acquisition must dispose of GL resources before exit callbacks release the context.";
  upstream = "https://github.com/hyprwm/hyprlock";
  removal = "The selected upstream passes the rejected-lock GL lifetime witness and the complete authentication lifecycle without this repair.";
  reviewedRevision = "0d735d35a92f53e0ee79b8cdeac66dacfcbc0ae3";
  inputPath = [ "hyprlock" ];
  apply =
    package:
    package.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./patches/hyprlock-graphics-cleanup.patch ];
    });
}
