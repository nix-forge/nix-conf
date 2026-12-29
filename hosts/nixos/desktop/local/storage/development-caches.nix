{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
let
  inherit (import ./.storage-roles.nix)
    cacheRoot
    dataMount
    scratchRoot
    workMount
    ;
  cfg = config.hardware.storage.encryptedRoot.capacity;
  cacheHome = config.home-manager.users.${config.system.primaryUser}.xdg.cacheHome;
  owner = config.users.users.${config.system.primaryUser};
  destinationRoot = "${cacheRoot}/development/${owner.name}";
  dataUnit = "${utils.escapeSystemdPath dataMount}.mount";
  workUnit = "${utils.escapeSystemdPath workMount}.mount";
  cargoIntermediates = "${scratchRoot}/${owner.name}/cargo-intermediates";
  readinessUnit = "desktop-development-caches-ready.service";
  caches = [
    {
      name = "cargo-build";
      path = "cargo-build";
    }
    {
      name = "go-build";
      path = "go-build";
    }
    {
      name = "go";
      path = "go";
    }
    {
      name = "uv";
      path = "uv";
    }
  ];
  destination = cache: "${destinationRoot}/${cache.name}";
  mountPoint = cache: "${cacheHome}/${cache.path}";
in
{
  config = lib.mkIf cfg.enable {
    systemd.services.desktop-development-caches-ready = {
      description = "Prepare private development caches on the data SSD";
      bindsTo = [
        dataUnit
        workUnit
      ];
      requires = [ "desktop-storage-cache-ready.service" ];
      after = [
        dataUnit
        workUnit
        "desktop-storage-cache-ready.service"
      ];
      path = with pkgs; [
        btrfs-progs
        coreutils
        util-linux
      ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        UMask = "0077";
      };
      script = ''
        set -euo pipefail
        [[ "$(findmnt --noheadings --raw --output FSTYPE,FSROOT --mountpoint ${lib.escapeShellArg dataMount})" == "btrfs /@data" ]]
        [[ "$(findmnt --noheadings --raw --output FSTYPE,FSROOT --mountpoint ${lib.escapeShellArg workMount})" == "btrfs /@work" ]]
        [[ ! -L ${lib.escapeShellArg cacheRoot} ]]
        btrfs subvolume show ${lib.escapeShellArg cacheRoot} >/dev/null
        for directory in ${
          lib.escapeShellArgs [
            "${cacheRoot}/development"
            destinationRoot
          ]
        }; do
          [[ ! -L "$directory" ]]
          install -d -m 0700 -o root -g root "$directory"
        done
        for directory in ${lib.escapeShellArgs (map destination caches)}; do
          [[ ! -L "$directory" ]]
          install -d -m 0700 -o ${lib.escapeShellArg owner.name} -g ${lib.escapeShellArg owner.group} "$directory"
        done

        # Reuse the existing workspace caches without copying their extents.
        # Run as the owner because both the scratch directory and link are user-writable.
        runuser -u ${lib.escapeShellArg owner.name} -- install -d -m 0700 ${
          lib.escapeShellArgs [
            cargoIntermediates
            cfg.tasks.directory
          ]
        }
        link=${lib.escapeShellArg "${destinationRoot}/cargo-build/intermediates"}
        if [[ -e "$link" || -L "$link" ]]; then
          [[ -L "$link" && "$(readlink -- "$link")" == ${lib.escapeShellArg cargoIntermediates} ]]
        else
          ln -sT -- ${lib.escapeShellArg cargoIntermediates} "$link"
        fi
      '';
    };

    systemd.automounts = map (cache: {
      where = mountPoint cache;
      wantedBy = [ "multi-user.target" ];
      # Let the home storage setup create the parent as a user-owned subvolume.
      requires = [ "desktop-home-subvolumes.service" ];
      after = [ "desktop-home-subvolumes.service" ];
      before = [
        "systemd-user-sessions.service"
        "umount.target"
      ];
      conflicts = [ "umount.target" ];
      unitConfig = {
        DefaultDependencies = false;
        AssertPathIsDirectory = cacheHome;
      };
      automountConfig.DirectoryMode = "0000";
    }) caches;

    systemd.mounts = map (cache: {
      what = destination cache;
      where = mountPoint cache;
      type = "none";
      options = "bind,nosuid,nodev";
      bindsTo = [
        dataUnit
        workUnit
      ];
      requires = [ readinessUnit ];
      after = [
        dataUnit
        workUnit
        readinessUnit
      ];
      before = [ "umount.target" ];
      conflicts = [ "umount.target" ];
      unitConfig.DefaultDependencies = false;
      mountConfig.DirectoryMode = "0000";
    }) caches;
  };
}
