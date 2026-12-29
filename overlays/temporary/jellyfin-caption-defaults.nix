_: {
  reason = "Jellyfin mutates shared caption defaults when reading one account's saved appearance.";
  upstream = "https://github.com/jellyfin/jellyfin-web/blob/v12.2/src/scripts/settings/userSettings.js";
  removal = "The upstream caption getter merges into a fresh object so account changes cannot alter defaults.";
  reviewedSources = {
    "pkgs/by-name/je/jellyfin-web" = "11c15a7e5478a5062f8292e93dc8ecb9ad8515853d910af62805d65f795bd57e";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./patches/jellyfin-caption-defaults.patch ];
    });
}
