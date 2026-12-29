{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
let
  cfg = config.services.nix-seal-volume-unlock;
  inherit (cfg) mountPoint;
  mountUnit = "${utils.escapeSystemdPath mountPoint}.mount";
  device = "/dev/mapper/${cfg.mapper}";
  inherit (lib) escapeShellArg;
  quotedImage = escapeShellArg cfg.image;
  quotedMapper = escapeShellArg cfg.mapper;
  quotedDevice = escapeShellArg device;
  expectedUuid = escapeShellArg cfg.uuid;
  remoteSlot = toString (if cfg.sshRecovery == null then 0 else cfg.sshRecovery.keySlot);
  service = "nix-seal.service";
  unlock = pkgs.writeShellApplication {
    name = "nix-seal-unlock";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.cryptsetup
      pkgs.systemd
      pkgs.util-linux
    ]
    ++ lib.optional (cfg.sshRecovery != null) pkgs.jq;
    text = ''
      if (( EUID != 0 )); then
        echo "Run nix-seal-unlock as root." >&2
        exit 1
      fi
      check_image() {
        if [[ $(cryptsetup luksUUID ${quotedImage}) != ${expectedUuid} ]]; then
          echo "The key image UUID differs from the configured nix-seal volume." >&2
          exit 1
        fi
      }

      remote=0
      ${lib.optionalString (cfg.sshRecovery != null) ''
        if [[ $# == 1 && $1 == --ssh-recovery ]]; then
          case "''${SSH_ORIGINAL_COMMAND-}" in
            status)
              if systemctl is-active --quiet ${escapeShellArg mountUnit} && systemctl is-active --quiet ${service}; then
                exit 0
              fi
              check_image
              if ! metadata=$(cryptsetup luksDump --dump-json-metadata ${quotedImage}); then
                exit 1
              fi
              if jq -e '.keyslots | has("${remoteSlot}")' >/dev/null <<< "$metadata"; then
                exit 3
              else
                status=$?
                # jq exits 1 for false. Other failures indicate invalid metadata.
                if [[ $status == 1 ]]; then
                  exit 4
                fi
                exit 1
              fi
              ;;
            unlock) remote=1 ;;
            *) exit 1 ;;
          esac
          shift
        fi
      ''}
      if (( $# )); then
        echo "Invalid nix-seal-unlock arguments." >&2
        exit 1
      fi

      umask 077
      ulimit -c 0
      exec 9>/run/nix-seal-unlock.lock
      if ! flock --nonblock 9; then
        echo "Another nix-seal unlock is in progress." >&2
        exit 1
      fi

      if [[ ! -b ${quotedDevice} ]]; then
        check_image
        if (( remote )); then
          timeout 30s cryptsetup open --readonly --batch-mode --key-slot=${remoteSlot} \
            --key-file=- --keyfile-size=64 ${quotedImage} ${quotedMapper}
        else
          if [[ ! -t 0 ]]; then
            echo "A terminal is required for the unlock prompt. Use ssh -t." >&2
            exit 1
          fi
          cryptsetup open --readonly ${quotedImage} ${quotedMapper}
        fi
      fi
      if [[ $(blockdev --getro ${quotedDevice}) != 1 ]]; then
        echo "The nix-seal mapping must be read-only." >&2
        exit 1
      fi

      systemctl start ${escapeShellArg mountUnit} ${service}
      systemctl is-active --quiet ${service}
      echo "nix-seal secrets are ready."
    '';
  };
in
{
  imports = [ ../services/ssh-post-quantum.nix ];

  options.services.nix-seal-volume-unlock = {
    enable = lib.mkEnableOption "late unlock of a dedicated nix-seal LUKS2 image";
    image = lib.mkOption {
      type = lib.types.strMatching "/var/lib/[^[:space:]]+";
      description = "Absolute path to the provisioned LUKS2 image.";
    };
    uuid = lib.mkOption {
      type = lib.types.strMatching "[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}";
      description = "UUID of the LUKS2 image. Another image is refused.";
    };
    mountPoint = lib.mkOption {
      type = lib.types.strMatching "/[^[:space:]]+";
      description = "Mount point of the volume that contains {option}`nixSeal.identity`.";
    };
    mapper = lib.mkOption {
      type = lib.types.strMatching "[a-zA-Z0-9][a-zA-Z0-9_-]*";
      description = "Name of the kernel device mapper mapping.";
    };
    sshRecovery = lib.mkOption {
      default = null;
      type = lib.types.nullOr (
        lib.types.submodule {
          options = {
            keySlot = lib.mkOption {
              type = lib.types.ints.between 0 31;
              description = "LUKS2 slot reserved for the remote recovery key.";
            };
            sourceAddress = lib.mkOption {
              type = lib.types.strMatching "[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+";
              description = "IPv4 address permitted to use the recovery SSH key.";
            };
            publicKey = lib.mkOption {
              type = lib.types.strMatching "ssh-mldsa-87 [a-zA-Z0-9+/=]+( [^\n]+)?";
              description = "Dedicated ML-DSA-87 public key for remote unlock.";
            };
          };
        }
      );
      description = "Authorization for a separately enrolled SSH recovery key.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion =
          (config.nixSeal.deferred or false) && lib.hasPrefix "${mountPoint}/" config.nixSeal.identity;
        message = "The volume unlock helper requires a deferred nixSeal identity below its mount point.";
      }
      {
        assertion = (config.fileSystems.${mountPoint}.device or null) == device;
        message = "The nix-seal service mount must use the volume unlock helper mapping.";
      }
      {
        assertion = cfg.sshRecovery == null || config.services.sshPostQuantum.enable;
        message = "Remote nix-seal volume unlock requires the ML-DSA SSH listener.";
      }
    ];
    environment.systemPackages = [ unlock ];

    services.sshPostQuantum.authorizedKeys.root = lib.mkIf (cfg.sshRecovery != null) [
      ''restrict,from="${cfg.sshRecovery.sourceAddress}",command="${lib.getExe unlock} --ssh-recovery" ${cfg.sshRecovery.publicKey}''
    ];
  };
}
