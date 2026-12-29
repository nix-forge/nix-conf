{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  retirePreview = pkgs.writeText "retire-boot-repair.sh" (
    myLib.writers.checkedShellText { inherit pkgs; } {
      name = "retire-boot-repair";
      text = ''
        # shellcheck shell=bash
        if [[ -L $1 && $(readlink -- "$1") == "$2/mkswap-swap-workstation.service" ]]; then
          rm -- "$1"
          rm -f -- "$2"
        fi
      '';
    }
  );
  checkedShellText = myLib.writers.checkedShellText { inherit pkgs; };
  desktopUid = toString config.users.users.${config.system.primaryUser}.uid;

  # Reclaim protection for interactive work, in GiB. With cgroup2 recursive
  # protection, any share a parent holds that no child claims is divided by
  # usage, so large agent groups absorbed most of it. Claim it explicitly and
  # keep every ancestor equal to the sum of the claims below it.
  protection = {
    session = 2;
    graphicalApps = 4;
    t3Server = 1;
    editor = 1;
  };
  appProtection = protection.graphicalApps + protection.t3Server + protection.editor;
  userProtection = "${toString (protection.session + appProtection)}G";

  # Units owned by Home Manager or created at runtime take a drop-in only.
  protectUnit = section: gib: {
    overrideStrategy = "asDropin";
    text = ''
      [${section}]
      MemoryLow=${toString gib}G
    '';
  };
in
{
  # zswap caches compressed pages in RAM in front of disk swap and writes the
  # coldest back as it fills. A full zram device instead kept cold pages in RAM
  # while newer ones went to disk. zswap needs disk swap behind it, so hosts
  # without the encrypted root keep the shared zram default.
  boot.zswap.enable = config.hardware.storage.encryptedRoot.enable;
  zramSwap.enable = !config.boot.zswap.enable;

  # Compressed swap is much cheaper than re-reading evicted files. Weigh
  # anonymous and file reclaim equally instead of strongly avoiding swap.
  boot.kernel.sysctl."vm.swappiness" = 100;

  # Every zswap page also holds a disk swap slot, so disk capacity bounds the
  # total. Keep this inside the encrypted root.
  swapDevices = lib.mkIf config.hardware.storage.encryptedRoot.enable [
    {
      device = "/swap/workstation";
      size = 24 * 1024;
      priority = -1;
    }
  ];

  # Other modules extend this option, which replaces its option-level default.
  hardware.storage.encryptedRoot.backup.exclude =
    lib.mkIf config.hardware.storage.encryptedRoot.enable
      (lib.mkAfter [ "/swap" ]);

  assertions = [
    {
      assertion =
        !config.hardware.storage.encryptedRoot.enable
        || lib.elem "/swap" config.hardware.storage.encryptedRoot.backup.exclude;
      message = "The workstation swap subvolume must be excluded from backups.";
    }
  ];

  systemd = {
    # Protection must be assigned at each ancestor. These are best-effort
    # reclaim protections, not preallocated RAM or immunity from the OOM killer.
    slices = {
      user.sliceConfig.MemoryLow = userProtection;
      "user-${desktopUid}".sliceConfig.MemoryLow = userProtection;
      # Without protection, idle homelab services that answer a person are
      # swapped out and the first request after a quiet period waits for
      # swap-in. This root slice has no ancestor to claim from, and no member
      # claims a share, so recursive protection divides it among them by usage.
      homelab_interactive.sliceConfig.MemoryLow = "2G";
    };
    services = {
      mkswap-swap-workstation = lib.mkIf config.hardware.storage.encryptedRoot.enable {
        # Swap precedes local-fs.target, while global tmpfiles runs after it.
        # Waiting for that service creates a cycle which can discard the
        # security-wrapper mount and prevent both graphical and SSH login.
        # Prepare only our directory here, after the upstream RequiresMountsFor
        # dependency has made its filesystem available, including on first boot.
        serviceConfig.ExecStartPre = [
          "${lib.getExe' pkgs.systemd "systemd-tmpfiles"} --create ${pkgs.writeText "workstation-swap.conf" "v /swap 0700 root root - -\n"}"
        ];
      };
      "user@${desktopUid}" = {
        overrideStrategy = "asDropin";
        serviceConfig.MemoryLow = userProtection;
      };
      # The daemon RAM/swap limits remain in system.nix.
      nix-daemon.serviceConfig.IOWeight = 50;
    };

    user.slices = {
      background.sliceConfig.IOWeight = 25;
      session.sliceConfig = {
        MemoryLow = "${toString protection.session}G";
        CPUWeight = 200;
        IOWeight = 200;
      };
      app.sliceConfig.MemoryLow = "${toString appProtection}G";
      app-graphical.sliceConfig.MemoryLow = "${toString protection.graphicalApps}G";
    };
    user.units = {
      "t3code.service" = protectUnit "Service" protection.t3Server;
      # Electron editors started outside the graphical slice create these.
      "app-code-.scope" = protectUnit "Scope" protection.editor;
    };
    # Nothing opts into ManagedOOM*=kill. Killing a whole cgroup on pressure
    # would end agent sessions that the kernel can otherwise reclaim around.
    oomd.enable = true;

    # Keep core dumps bounded on the encrypted root filesystem.
    coredump.settings.Coredump = {
      ProcessSizeMax = "256M";
      Storage = "external";
      ExternalSizeMax = "256M";
      MaxUse = "1G";
      KeepFree = "4G";
    };
  };

  # Retire the scoped repair only when this cycle-free configuration activates.
  # It lets the already-booted generation recover without switching unrelated
  # pending configuration. Leave any replacement owned by another task intact.
  system.activationScripts.desktopBootReliabilityCleanup.text = checkedShellText {
    name = "retire-boot-repair";
    text = ''
      source ${retirePreview} \
        /etc/systemd/system.control/mkswap-swap-workstation.service \
        /nix/var/nix/gcroots/desktop-boot-reliability
    '';
  };

  system.build.desktopMemoryPolicy = pkgs.linkFarm "desktop-memory-policy" (
    [
      {
        name = "backup-command";
        path = config.home-manager.backupCommand;
      }
      {
        name = "coredump.conf";
        path = config.environment.etc."systemd/coredump.conf".source;
      }
      {
        name = "preserve-configuration.sh";
        path =
          pkgs.writeText "preserve-configuration.sh"
            config.home-manager.users.${config.system.primaryUser}.home.activation.preserveConfigurationConflicts.data;
      }
      {
        name = "backup-policy-cleanup.sh";
        path = pkgs.writeText "desktop-backup-policy-cleanup.sh" (
          config.system.activationScripts.desktopBackupPolicyCleanup.text or ""
        );
      }
      {
        name = "manifest.json";
        path = pkgs.writeText "desktop-memory-manifest.json" (
          builtins.toJSON {
            inherit (config.systemd.coredump.settings) Coredump;
            temporaryStorage = {
              useTmpfs = config.boot.tmp.useTmpfs;
              cleanOnBoot = config.boot.tmp.cleanOnBoot;
            };
            swap = map (s: {
              inherit (s)
                device
                realDevice
                priority
                randomEncryption
                ;
            }) config.swapDevices;
            sleep = config.systemd.sleep.settings.Sleep;
            assertions = map (a: a.message) (lib.filter (a: !a.assertion) config.assertions);
            backups = lib.mapAttrs (name: job: {
              inherit (job) exclude;
              inherit (config.systemd.services."restic-backups-${name}".serviceConfig)
                MemoryHigh
                MemoryMax
                MemorySwapMax
                ;
            }) config.services.restic.backups;
          }
        );
      }
    ]
    ++
      map
        (name: {
          name = "user/${name}.slice";
          path = "${config.systemd.user.units."${name}.slice".unit}/${name}.slice";
        })
        [
          "session"
          "app"
          "app-graphical"
          "background"
        ]
    ++
      map
        (name: {
          name = "system/${name}";
          path = "${config.systemd.units.${name}.unit}/${name}";
        })
        [
          "user.slice"
          "user-${desktopUid}.slice"
          "user@${desktopUid}.service"
          "nix-daemon.service"
          "homelab_interactive.slice"
        ]
    ++
      map
        (name: {
          name = "user/${name}.service.d/60-memory.conf";
          path =
            config.home-manager.users.${config.system.primaryUser}.xdg.configFile."systemd/user/${name}.service.d/60-memory.conf".source;
        })
        [
          "hypridle"
          "noctalia"
        ]
    ++ lib.concatLists (
      lib.mapAttrsToList (name: job: [
        {
          name = "backups/${name}/restic";
          path = job.package;
        }
        {
          name = "backups/${name}/excludes";
          path = pkgs.writeText "${name}-backup-excludes" (lib.concatStringsSep "\n" job.exclude + "\n");
        }
        {
          name = "backups/${name}/unit";
          path = "${
            config.systemd.units."restic-backups-${name}.service".unit
          }/restic-backups-${name}.service";
        }
      ]) config.services.restic.backups
    )
    ++ lib.concatLists (
      lib.mapAttrsToList (name: _: [
        {
          name = "backups/desktop-${name}/verify-unit";
          path = "${
            config.systemd.units."desktop-backup-verify-${name}.service".unit
          }/desktop-backup-verify-${name}.service";
        }
        {
          name = "backups/desktop-${name}/cold-unit";
          path = "${
            config.systemd.units."desktop-backup-cold-${name}.service".unit
          }/desktop-backup-cold-${name}.service";
        }
      ]) config.hardware.storage.encryptedRoot.backup.destinations
    )
    ++ [
      {
        name = "user/app-org.chromium.Chromium-.scope.d/50-oom-policy.conf";
        path =
          config.home-manager.users.${config.system.primaryUser}.xdg.configFile."systemd/user/app-org.chromium.Chromium-.scope.d/50-oom-policy.conf".source;
      }
      {
        name = "user/app-org.chromium.Chromium-.scope.d/70-swap-headroom.conf";
        path =
          config.home-manager.users.${config.system.primaryUser}.xdg.configFile."systemd/user/app-org.chromium.Chromium-.scope.d/70-swap-headroom.conf".source;
      }
    ]
  );
}
