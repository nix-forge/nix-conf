{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  cfg = config.security.sharing;
  inherit (config.system) primaryUser;
  checkedShellText = myLib.writers.checkedShellText { inherit pkgs; };
  # nix-darwin need not manage the primary user's account or know its home.
  primaryHome = lib.attrByPath [ primaryUser "home" ] null config.users.users;
  publicDirectory = "${if primaryHome == null then "/Users/${primaryUser}" else primaryHome}/Public";
in
{
  options.security.sharing = {
    disableScreenSharing = lib.mkEnableOption "" // {
      description = ''
        Whether to disable the Screen Sharing launchd job and close its
        listening socket at every activation.
      '';
    };

    removePublicShare = lib.mkEnableOption "" // {
      description = ''
        Whether to remove the file share that exports the primary user's Public
        directory. Turning this off again does not recreate the share.
      '';
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.disableScreenSharing {
      system.activationScripts.postActivation.text = lib.mkAfter (checkedShellText {
        name = "disable-screen-sharing";
        text = ''
          # shellcheck shell=bash
          sharing_job=system/com.apple.screensharing
          /bin/launchctl disable "$sharing_job" || exit 1
          if /bin/launchctl print "$sharing_job" >/dev/null 2>&1; then
            /bin/launchctl bootout "$sharing_job" || exit 1
          fi
        '';
      });
    })
    (lib.mkIf cfg.removePublicShare {
      assertions = [
        {
          assertion = primaryUser != null;
          message = "security.sharing.removePublicShare requires system.primaryUser.";
        }
      ];

      # Match the share by path, independent of the account's display name or
      # the share's localized label.
      system.activationScripts.postActivation.text = lib.mkAfter (checkedShellText {
        name = "remove-public-share";
        text = ''
          # shellcheck shell=bash
          public_directory=${lib.escapeShellArg publicDirectory}
          /usr/bin/dscl . -list /SharePoints 2>/dev/null |
            while IFS= read -r share_name; do
              share_path=$(/usr/bin/dscl . -read "/SharePoints/$share_name" directory_path 2>/dev/null) || continue
              share_path=$(printf '%s\n' "$share_path" | /usr/bin/sed 's/^directory_path: *//')
              if [ "$share_path" = "$public_directory" ]; then
                /usr/sbin/sharing -r "$share_name" >/dev/null 2>&1 || true
              fi
            done || true
        '';
      });
    })
  ];
}
