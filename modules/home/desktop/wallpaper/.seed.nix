# Session-start seeding, so a new library has images to rotate.
{
  config,
  lib,
  myLib,
  pkgs,
  fetcherTimeoutMinutes,
  fetcherUnits,
}:
let
  writeBashTemplate = myLib.writers.writeBashTemplate { inherit pkgs; };
  cfg = config.desktop.wallpaper;

  wallpaperSeed = writeBashTemplate {
    name = "desktop-wallpaper-seed";
    text = ''
      #!/usr/bin/env bash
      set -euo pipefail
      export PATH="@runtimePath@"

      # Run each source serially. The source services retain their individual
      # sandbox, network policy, image validation, and cache limits.
      source_units=(@sourceUnits@)
      for source_unit in "''${source_units[@]}"; do
        for _ in $(seq 1 @initialFetches@); do
          # A source can legitimately reject an oversized or non-wallpaper asset.
          # Continue seeding the other source libraries in that case.
          @systemctl@ --user start "$source_unit" || true
        done
      done
      if [[ ! -s @currentWallpaper@ ]]; then
        @systemctl@ --user start --no-block desktop-wallpaper-rotate.service
      fi
    '';
    dir = "bin";
    replacements = {
      systemctl = lib.getExe' pkgs.systemd "systemctl";
      runtimePath = lib.makeBinPath [ pkgs.coreutils ];
      sourceUnits = lib.concatStringsSep " " (map lib.escapeShellArg fetcherUnits);
      initialFetches = toString cfg.initialFetches;
      currentWallpaper = lib.escapeShellArg "${config.xdg.stateHome}/desktop-wallpaper/current";
    };
  };
in
{
  systemd.user = {
    services.desktop-wallpaper-seed = {
      Unit = {
        Description = "Seed the local desktop wallpaper library";
        After = [
          "network-online.target"
          "desktop-wallpaper-directories.service"
          "awww.service"
        ];
        Requires = [ "desktop-wallpaper-directories.service" ];
      };
      Service = {
        Type = "oneshot";
        ExecStart = lib.getExe' wallpaperSeed "desktop-wallpaper-seed";
        TimeoutStartSec = "${
          toString (cfg.initialFetches * builtins.length fetcherUnits * fetcherTimeoutMinutes + 1)
        }min";
        UMask = "0077";
      };
    };

    timers.desktop-wallpaper-seed = {
      Unit.Description = "Seed desktop wallpapers after graphical-session startup";
      Timer = {
        OnActiveSec = "15s";
        Unit = "desktop-wallpaper-seed.service";
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
