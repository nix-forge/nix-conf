_: {
  reason = "Jellyfin mutates shared caption defaults when reading one account's saved appearance.";
  upstream = "https://github.com/jellyfin/jellyfin-web/blob/v12.2/src/scripts/settings/userSettings.js";
  removal = "The upstream caption getter merges into a fresh object so account changes cannot alter defaults.";
  reviewedRevision = "c555305170f8bdcc9d420912c04cdf3d6d61d08c";
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./patches/jellyfin-caption-defaults.patch ];
    });
}
