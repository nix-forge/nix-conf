# The registry of image sources, with the fetch service and timer of each.
{
  config,
  lib,
  myLib,
  pkgs,
  catalog,
  wallpaperPolicy,
}:
let
  cfg = config.desktop.wallpaper;

  wikimediaCommons = import ./.commons.nix {
    inherit
      config
      lib
      myLib
      pkgs
      catalog
      wallpaperPolicy
      ;
  };
  astronomy = import ./.astronomy.nix {
    inherit
      config
      lib
      myLib
      pkgs
      wallpaperPolicy
      ;
  };

  # Install every reviewed connection so runtime switches also work when the
  # declarative default is off. An empty effective plan performs no network I/O.
  # Keep the source order for serial seeding.
  fetchers =
    map
      (
        source:
        let
          name = "desktop-wallpaper-fetch-${source.slug}";
        in
        source
        // {
          inherit name;
          package = source.build name source.connection;
        }
      )
      [
        {
          connection = "wikimediaCommons";
          slug = "wikimedia-commons";
          label = "Wikimedia Commons";
          inherit (wikimediaCommons) build options;
        }
        {
          connection = "esaHubble";
          slug = "esa-hubble";
          label = "ESA/Hubble";
          inherit (astronomy) build options;
        }
        {
          connection = "esaWebb";
          slug = "esa-webb";
          label = "ESA/Webb";
          inherit (astronomy) build options;
        }
      ];
  fetcherUnits = map (fetcher: "${fetcher.name}.service") fetchers;
  fetcherTimeoutMinutes = 5;
in
{
  inherit fetcherTimeoutMinutes fetcherUnits;

  connectionOptions = builtins.listToAttrs (
    map (fetcher: lib.nameValuePair fetcher.connection fetcher.options) fetchers
  );

  config = {
    home.packages = map (fetcher: fetcher.package) fetchers;

    systemd.user = {
      services = builtins.listToAttrs (
        map (
          fetcher:
          lib.nameValuePair fetcher.name {
            Unit = {
              Description = "Fetch one reviewed ${fetcher.label} wallpaper";
              After = [
                "network-online.target"
                "awww.service"
                "desktop-wallpaper-directories.service"
              ];
              Wants = [ "awww.service" ];
              Requires = [ "desktop-wallpaper-directories.service" ];
            };
            Service = {
              Type = "oneshot";
              ExecStart = lib.getExe' fetcher.package fetcher.name;
              TimeoutStartSec = "${toString fetcherTimeoutMinutes}min";
              UMask = "0077";
              NoNewPrivileges = true;
              PrivateTmp = true;
              ProtectHome = "read-only";
              ProtectSystem = "strict";
              ReadWritePaths = [
                cfg.directory
                "${config.xdg.stateHome}/desktop-wallpaper"
              ];
              RestrictAddressFamilies = [
                "AF_UNIX"
                "AF_INET"
                "AF_INET6"
              ];
            };
          }
        ) fetchers
      );

      timers = builtins.listToAttrs (
        map (
          fetcher:
          lib.nameValuePair fetcher.name {
            Unit.Description = "Fetch a new ${fetcher.label} wallpaper at low frequency";
            Timer = {
              OnCalendar = cfg.connections.${fetcher.connection}.interval;
              RandomizedDelaySec = "2h";
              Persistent = true;
            };
            Install.WantedBy = [ "graphical-session.target" ];
          }
        ) fetchers
      );
    };
  };
}
