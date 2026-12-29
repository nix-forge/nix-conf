{
  config,
  lib,
  myLib,
  pkgs,
  utils,
  ...
}:
let
  checkedShellText = myLib.writers.checkedShellText { inherit pkgs; };
  writeShellApplication = myLib.writers.writeShellApplication { inherit pkgs; };
  inherit (import ../storage/.storage-roles.nix) bulkLockPath dataMount homelabMount;
  homelabScrubService = "btrfs-scrub-${utils.escapeSystemdPath homelabMount}";
  homelabKeyFile = config.hardware.storage.encryptedRoot.homelabKeyFile;
  rootScrubPolicy = pkgs.writeText "desktop-root-scrub.json" (
    builtins.toJSON {
      stateDirectory = "/var/lib/desktop-storage";
      bulkLock = bulkLockPath;
      swapfile = "/swap/workstation";
      swapUnit = "swap-workstation.swap";
    }
  );
  rootScrubProgram = lib.getExe' pkgs.workstation-runtime.desktopStorageRuntime "desktop-root-scrub";
  rootScrub = writeShellApplication {
    name = "desktop-root-scrub";
    runtimeInputs = [
      pkgs.btrfs-progs
      pkgs.util-linux
      config.systemd.package
    ];
    text = ''exec ${rootScrubProgram} ${rootScrubPolicy} "$@"'';
  };
  systemctl = lib.getExe' config.systemd.package "systemctl";
  reclaim = writeShellApplication {
    name = "desktop-btrfs-data-reclaim";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.util-linux
    ];
    text = ''
      state=$1 mount=$2
      # The controls sit under the filesystem UUID, which the configuration does
      # not carry: mounts are addressed by label and mapper name.
      uuid=$(findmnt -rnC -t btrfs -o UUID --mountpoint "$mount" | head -n 1) || uuid=
      controls=/sys/fs/btrfs/$uuid/allocation/data
      if [[ -z $uuid || ! -d $controls ]]; then
        if [[ $state == 0 ]]; then exit 0; fi
        echo "No mounted Btrfs filesystem at $mount" >&2
        exit 1
      fi
      printf '%s\n' "$state" >"$controls/dynamic_reclaim"
      printf '%s\n' "$state" >"$controls/periodic_reclaim"
    '';
  };
  reclaimService = mount: mountUnits: {
    description = "Return sparse Btrfs data block groups on ${mount} to unallocated space";
    wantedBy = [ "multi-user.target" ] ++ mountUnits;
    bindsTo = mountUnits;
    after = mountUnits;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${lib.getExe reclaim} 1 ${mount}";
      ExecStop = "${lib.getExe reclaim} 0 ${mount}";
    };
  };
in
{
  options.hardware.storage.homelabHdd.enable =
    lib.mkEnableOption "the separately provisioned encrypted homelab HDD";

  config = {
    assertions = [
      {
        assertion =
          !config.hardware.storage.homelabHdd.enable || config.hardware.storage.encryptedRoot.enable;
        message = "Automatic homelab HDD unlocking requires the encrypted Disko root for its private key.";
      }
    ];

    boot.initrd.supportedFilesystems = [ "btrfs" ];

    environment.etc."crypttab" = lib.mkIf config.hardware.storage.homelabHdd.enable {
      text = lib.mkBefore ''
        homelab /dev/disk/by-partlabel/HOMELAB-CRYPT ${homelabKeyFile} luks,noauto,nofail,headless,x-systemd.device-timeout=10s
      '';
    };

    # An automount is a mount point even while the HDD is locked. Inspect the
    # actual filesystem without accessing the path and triggering an unlock.
    systemd.services.${homelabScrubService} = lib.mkIf config.hardware.storage.homelabHdd.enable {
      description = "Scrub the mounted encrypted homelab HDD";
      serviceConfig = {
        Type = "oneshot";
        IOSchedulingClass = "idle";
        CPUSchedulingPolicy = "idle";
        Nice = 19;
      };
      path = [
        pkgs.btrfs-progs
        pkgs.util-linux
      ];
      script = checkedShellText {
        name = "homelab-scrub";
        text = ''
          if findmnt -rnC -t btrfs --mountpoint ${homelabMount} >/dev/null; then
            btrfs scrub start -B -d -r ${homelabMount}
          fi
        '';
      };
    };
    systemd.timers.${homelabScrubService} = lib.mkIf config.hardware.storage.homelabHdd.enable {
      description = "Monthly encrypted homelab HDD scrub";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "Sun *-*-01..07 03:00:00";
        Persistent = true;
        AccuracySec = "1h";
        RandomizedDelaySec = "2h";
      };
    };

    # One scrub per Btrfs filesystem covers all of its subvolumes.
    services.btrfs.autoScrub = {
      enable = true;
      interval = "Sun *-*-01..07 03:00:00";
      limit = "800M";
      fileSystems = [
        "/"
        dataMount
      ];
    };
    system.build.desktopRootScrub = rootScrub;
    # The existing monthly root timer uses this guarded instance. The data
    # volume retains the upstream template because it has no active swapfile.
    systemd.services."btrfs-scrub@-" = lib.mkIf config.hardware.storage.encryptedRoot.enable {
      description = "Complete root Btrfs scrub with guarded temporary swapfile suspension";
      unitConfig.ConditionPathIsMountPoint = "/";
      serviceConfig = {
        Type = "oneshot";
        # Reclaim holds the exclusive operation that swap activation refuses to
        # share, and this scrub reactivates the swapfile when it ends. Reclaim
        # resumes only after the swapfile recovery succeeded.
        ExecStartPre = "${systemctl} stop desktop-btrfs-reclaim-root.service";
        ExecStart = "${lib.getExe rootScrub} run";
        ExecStopPost = [
          "${lib.getExe rootScrub} recover"
          "-${systemctl} start --no-block desktop-btrfs-reclaim-root.service"
        ];
        TimeoutStartSec = "3h";
        TimeoutStopSec = "5min";
        KillMode = "mixed";
        MemoryMax = "512M";
        UMask = "0077";
        Nice = 19;
        IOSchedulingClass = "idle";
      };
    };

    # The kernel leaves data reclaim off and forgets the setting at every
    # mount, so a sparse block group is never returned and metadata cannot grow
    # once every chunk is assigned. Dynamic reclaim relocates data block groups
    # only while fewer than ten chunks are unallocated, so it is idle on a
    # filesystem with spare chunks. The homelab disk has ample unallocated
    # space and is left alone; a unit for it must be wanted only by its mount,
    # never by a boot target, because binding to the mount unlocks the disk.
    # Removable when the kernel enables reclaim by default.
    systemd.services.desktop-btrfs-reclaim-root =
      lib.mkIf config.hardware.storage.encryptedRoot.enable
        (reclaimService "/" [ ]);
    systemd.services.desktop-btrfs-reclaim-data =
      lib.mkIf config.hardware.storage.encryptedRoot.enable
        (reclaimService dataMount [ "${utils.escapeSystemdPath dataMount}.mount" ]);

    # Batch TRIM avoids continuous discards during large Nix store collections.
    systemd.services.fstrim.unitConfig.ConditionACPower = true;

    systemd.timers."btrfs-scrub@".timerConfig = {
      AccuracySec = lib.mkForce "1h";
      RandomizedDelaySec = "2h";
    };
  };
}
