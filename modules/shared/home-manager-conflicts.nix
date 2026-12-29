# Keep configuration that Home Manager did not write instead of failing the
# activation or overwriting it. The NixOS side supplies the backup command for
# regular files. Home Manager skips the command for symlinks it does not own,
# so homes list those which activation preserves before the collision check.
{
  nixos =
    {
      lib,
      myLib,
      options,
      pkgs,
      ...
    }:
    {
      # Without the Home Manager NixOS module there is nothing to back up.
      # Each backup has a private, unique directory.
      config = lib.optionalAttrs (options ? home-manager) {
        home-manager.backupCommand = lib.mkDefault (
          lib.getExe (
            myLib.writers.writeShellApplication { inherit pkgs; } {
              name = "home-manager-preserve-file";
              runtimeInputs = [ pkgs.coreutils ];
              text = ''
                # shellcheck shell=bash
                if [[ $# != 1 || ! -e $1 && ! -L $1 ]]; then
                  echo "Expected one existing Home Manager conflict path" >&2
                  exit 1
                fi
                umask 077
                backup_root="''${XDG_STATE_HOME:-$HOME/.local/state}/home-manager/conflicts"
                mkdir -p -- "$backup_root"
                backup_dir=$(mktemp -d "$backup_root/backup.XXXXXXXX")
                printf '%s\n' "$1" >"$backup_dir/original-path"
                # Dereference file symlinks so garbage collection cannot erase the
                # preserved content of a manually installed Nix-store configuration.
                if [[ -L $1 && ! -e $1 ]]; then
                  printf 'Symlink target was unavailable at backup time.\n' >"$backup_dir/content-unavailable"
                else
                  cp -aL -- "$1" "$backup_dir/content"
                fi
                mv -- "$1" "$backup_dir/original"
                printf 'Preserved unmanaged configuration in %s\n' "$backup_dir" >&2
              '';
            }
          )
        );
      };
    };

  homeManager =
    {
      config,
      lib,
      myLib,
      osConfig,
      pkgs,
      ...
    }:
    let
      cfg = config.home.preserveForeignLinks;
      inherit (config.home) homeDirectory;
      targets = map (lib.removePrefix "${homeDirectory}/") cfg.targets;
      selected =
        name: file:
        file.enable
        && (
          lib.elem file.target targets
          || lib.any (
            pattern: builtins.match pattern (builtins.unsafeDiscardStringContext name) != null
          ) cfg.namePatterns
        );
      paths = map (
        file: if lib.hasPrefix "/" file.target then file.target else "${homeDirectory}/${file.target}"
      ) (lib.attrValues (lib.filterAttrs selected config.home.file));
    in
    {
      options.home.preserveForeignLinks = {
        targets = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = lib.literalExpression ''[ "''${config.xdg.configHome}/hypr/hyprland.lua" ]'';
          description = "Managed file targets, absolute or relative to the home directory.";
        };
        namePatterns = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ ".*/User/settings[.]json" ];
          description = "Regular expressions matching whole {option}`home.file` attribute names.";
        };
        command = lib.mkOption {
          type = lib.types.nullOr (lib.types.either lib.types.str lib.types.path);
          default = osConfig.home-manager.backupCommand or null;
          defaultText = lib.literalExpression "osConfig.home-manager.backupCommand or null";
          description = "Program which moves one conflicting path out of the way.";
        };
      };

      config = lib.mkIf (cfg.targets != [ ] || cfg.namePatterns != [ ]) {
        assertions = [
          {
            assertion = cfg.command != null;
            message = "home.preserveForeignLinks needs home-manager.backupCommand on the host, or its own command.";
          }
        ];
        # Foreign symlinks only: managed links and dry runs stay intact.
        home.activation.preserveConfigurationConflicts = lib.hm.dag.entryBefore [ "checkLinkTargets" ] (
          myLib.writers.checkedShellText { inherit pkgs; } {
            name = "preserve-configuration-symlinks";
            text =
              myLib.templates.renderText
                {
                  name = "preserve-configuration-symlinks.sh";
                  text = ''
                    # shellcheck shell=bash
                    # shellcheck disable=SC2043 # Nix renders zero or more separately quoted paths.
                    for conflict in @configurationPaths@; do
                      if [[ -L $conflict && "$(readlink -- "$conflict")" != @builtins_storeDir@/*-home-manager-files/* ]]; then
                        run @backupCommand@ "$conflict"
                      fi
                    done
                  '';
                }
                {
                  configurationPaths = lib.escapeShellArgs paths;
                  builtins_storeDir = builtins.storeDir;
                  backupCommand = "${cfg.command}";
                };
          }
        );
      };
    };
}
