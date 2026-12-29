# Home Manager's own App Management check resets the user's TCC decision before
# retrying. Replace it with the same probe that only reports the missing consent.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.targets.darwin.copyApps;
in
{
  targets.darwin.copyApps.enableChecks = false;

  home.activation.checkAppManagementPermission =
    lib.mkIf (pkgs.stdenv.hostPlatform.isDarwin && cfg.enable)
      (
        lib.hm.dag.entryBefore [ "copyApps" ] ''
          copyAppsDirectory=${lib.escapeShellArg cfg.directory}
          # A symlink is a leftover from linkApps, which copyApps migrates.
          if [[ ! -L "$copyAppsDirectory" ]]; then
            for appBundle in "$copyAppsDirectory"/*.app; do
              if [[ -d "$appBundle" ]] && ! run /usr/bin/touch "$appBundle/.DS_Store" &> /dev/null; then
                printf >&2 'error: permission denied when updating apps; App Management permissions were left unchanged.\n'
                printf >&2 'In System Settings > Privacy & Security > App Management, grant access to the terminal running this command, then rerun it.\n'
                printf >&2 'Over SSH, run Home Manager in a graphical session or allow full disk access for remote users.\n'
                exit 1
              fi
            done
          fi
        ''
      );
}
