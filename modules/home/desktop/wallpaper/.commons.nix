# The Wikimedia Commons source: its connection options and fetch command.
{
  config,
  lib,
  myLib,
  pkgs,
  catalog,
  wallpaperPolicy,
}:
let
  writeBashTemplate = myLib.writers.writeBashTemplate { inherit pkgs; };
  inherit (pkgs.workstation-runtime) wallpaperTools;
  cfg = config.desktop.wallpaper;
in
{
  build =
    name: connection:
    writeBashTemplate {
      inherit name;
      text = ''
        #!/usr/bin/env bash
        set -euo pipefail
        export PATH="@runtimePath@"
        exec @executable@ @policy@ "$@"
      '';
      dir = "bin";
      replacements = {
        runtimePath = lib.makeBinPath [
          pkgs.curl
          pkgs.file
          pkgs.imagemagick
        ];
        executable = lib.getExe' wallpaperTools "wallpaper-fetch-commons";
        policy = pkgs.writeText "wallpaper-commons-policy.json" (
          builtins.toJSON {
            inherit (cfg) directory;
            state = "${config.xdg.stateHome}/desktop-wallpaper";
            policyCommand = lib.getExe wallpaperPolicy;
            quality = catalog.commonsQuality;
            maxCandidatePages = cfg.connections.${connection}.maxCandidatePages;
            maxCandidateDownloads = cfg.connections.${connection}.maxCandidateDownloads;
            licenses = cfg.connections.${connection}.licenses;
            width = cfg.rotation.width;
            height = cfg.rotation.height;
            userAgent = cfg.connections.${connection}.userAgent;
            maxFileSizeBytes = cfg.connections.${connection}.maxFileSizeMiB * 1024 * 1024;
            maxImages = cfg.connections.${connection}.maxImages;
          }
        );
      };
    };

  options = {
    enable = lib.mkEnableOption "a daily, bounded Wikimedia Commons photography wallpaper fetch";

    maxCandidatePages = lib.mkOption {
      type = lib.types.ints.between 1 10;
      default = 3;
      description = "Maximum sequential category pages scanned per fetch. Continuation is saved between runs so rejected or cached files cannot trap discovery on the first page.";
    };

    maxCandidateDownloads = lib.mkOption {
      type = lib.types.ints.between 1 5;
      default = 3;
      description = "Maximum original-image download attempts per fetch; at most one accepted wallpaper is installed.";
    };

    licenses = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "CC0"
        "Public domain"
        "Public Domain"
      ];
      description = "Exact accepted Commons LicenseShortName values. Attribution, licence URL and source metadata are retained beside each cropped derivative.";
    };

    interval = lib.mkOption {
      type = lib.types.str;
      default = "daily";
      description = "Systemd calendar expression for the low-frequency Wikimedia Commons fetch.";
    };

    userAgent = lib.mkOption {
      type = lib.types.str;
      default = "desktop-wallpaper/1.0";
      description = "Descriptive User-Agent sent to the Wikimedia API. Wikimedia asks for contact details, so set your own.";
    };

    maxFileSizeMiB = lib.mkOption {
      type = lib.types.ints.between 5 512;
      default = 150;
      description = "Maximum accepted Commons original-image size, in MiB. This matches the other wallpaper sources so a source does not silently lower image quality.";
    };

    maxImages = lib.mkOption {
      type = lib.types.ints.between 1 120;
      default = 30;
      description = "Maximum Commons images retained in the local private cache.";
    };
  };
}
