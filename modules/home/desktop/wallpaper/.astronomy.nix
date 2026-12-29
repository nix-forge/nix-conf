# The ESA/Hubble and ESA/Webb sources, which share their connection options and
# fetch command.
{
  config,
  lib,
  myLib,
  pkgs,
  wallpaperPolicy,
}:
let
  writeShellApplication = myLib.writers.writeShellApplication { inherit pkgs; };
  inherit (pkgs.workstation-runtime) wallpaperTools;
  cfg = config.desktop.wallpaper;
in
{
  build =
    name: connection:
    writeShellApplication {
      inherit name;
      runtimeInputs = [
        pkgs.curl
        pkgs.imagemagick
      ];
      text =
        myLib.templates.renderText
          {
            name = "fetch-wallpaper-collection.sh";
            text = ''
              # shellcheck shell=bash
              plan=$(mktemp)
              trap 'rm -f -- "$plan"' EXIT
              @lib_getExe_wallpaperPolicy@ plan @connection@ >"$plan"
              # Configuration paths are escaped literals, including dollar signs.
              # shellcheck disable=SC2016
              @fetchExecutable@ \
                --connection @connection@ --plan "$plan" \
                --directory @lib_escapeShellArg_cfg_directory@ \
                --state @lib_escapeShellArg_config_xdg_stateHome_desktop_wallpaper@ \
                --width @toString_cfg_rotation_width@ --height @toString_cfg_rotation_height@ \
                --max-images @toString_cfg_connections_connection_maxImages@ \
                --max-pages @toString_cfg_connections_connection_maxCandidatePages@ \
                --max-downloads @toString_cfg_connections_connection_maxCandidateDownloads@
            '';
          }
          {
            lib_getExe_wallpaperPolicy = lib.getExe wallpaperPolicy;
            inherit connection;
            fetchExecutable = lib.getExe' wallpaperTools "wallpaper-fetch-d2d";
            lib_escapeShellArg_cfg_directory = lib.escapeShellArg cfg.directory;
            lib_escapeShellArg_config_xdg_stateHome_desktop_wallpaper = lib.escapeShellArg "${config.xdg.stateHome}/desktop-wallpaper";
            toString_cfg_rotation_width = toString cfg.rotation.width;
            toString_cfg_rotation_height = toString cfg.rotation.height;
            toString_cfg_connections_connection_maxImages = toString cfg.connections.${connection}.maxImages;
            toString_cfg_connections_connection_maxCandidatePages =
              toString
                cfg.connections.${connection}.maxCandidatePages;
            toString_cfg_connections_connection_maxCandidateDownloads =
              toString
                cfg.connections.${connection}.maxCandidateDownloads;
          };
    };

  options = {
    enable = lib.mkEnableOption "curated ESA observation wallpapers";
    interval = lib.mkOption {
      type = lib.types.str;
      default = "daily";
      description = "Calendar expression for bounded discovery, including newly published observations.";
    };
    maxCandidatePages = lib.mkOption {
      type = lib.types.ints.between 1 3;
      default = 1;
      description = "Maximum feed pages inspected per run; progress persists between runs.";
    };
    maxCandidateDownloads = lib.mkOption {
      type = lib.types.ints.between 1 3;
      default = 3;
      description = "Maximum source rendition downloads per run; at most one wallpaper is installed.";
    };
    maxImages = lib.mkOption {
      type = lib.types.ints.between 1 120;
      default = 20;
      description = "Maximum retained wallpapers for this connection.";
    };
  };
}
