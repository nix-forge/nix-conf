_: {
  lib.desktopDiskLayout =
    {
      lib,
      systemDisk ? "/dev/disk/by-id/UNCONFIGURED-SYSTEM",
      dataDisk ? "/dev/disk/by-id/UNCONFIGURED-DATA",
      ...
    }:
    let
      roles = import ./.storage-roles.nix;
      # Installed mounts use partition labels and mapper names. Physical disk IDs
      # are supplied only to the offline installer, never required for a rebuild.
      # These deliberately nonexistent defaults cannot select a physical drive.
      checkedDisk =
        disk:
        if lib.hasPrefix "/dev/disk/by-id/" disk && !lib.hasInfix "/../" disk then
          disk
        else
          throw "Disko requires an explicitly verified /dev/disk/by-id path.";
      btrfsOptions = [
        "compress=zstd:1"
        "noatime"
        "nodiscard"
      ];
      optionalOptions = btrfsOptions ++ [
        # Data mounts hold user files and VM images, not host device nodes or
        # privileged executables. These VFS flags apply to each subvolume mount.
        "nodev"
        "nosuid"
        "nofail"
        # This covers key derivation, which competes with the rest of startup.
        # An absent drive still fails after the shorter limit in crypttab.
        "x-systemd.device-timeout=90s"
      ];
      subvolume = mountpoint: {
        inherit mountpoint;
        mountOptions = btrfsOptions;
      };
      dataSubvolume = mountpoint: {
        inherit mountpoint;
        mountOptions = optionalOptions;
      };
      btrfs = label: subvolumes: {
        type = "btrfs";
        extraArgs = [
          "-f"
          "-L"
          label
          "-d"
          "single"
          "-m"
          "dup"
        ];
        inherit subvolumes;
        # Disko creates these directly, bypassing Snapper's private-directory
        # setup. Apply the mode before the installer can restore user data.
        postCreateHook = ''
          (
            snapshot_mount=$(mktemp -d)
            mount "$device" "$snapshot_mount" -o subvolid=5
            trap 'umount "$snapshot_mount"; rmdir "$snapshot_mount"' EXIT
            ${lib.concatMapStringsSep "\n" (name: ''chmod 0700 "$snapshot_mount/${name}"'') (
              lib.filter (lib.hasSuffix "/.snapshots") (builtins.attrNames subvolumes)
            )}
          )
        '';
      };
      luks = name: content: {
        type = "luks";
        inherit name content;
        extraFormatArgs = [
          "--type"
          "luks2"
          "--pbkdf"
          "argon2id"
        ];
        settings.allowDiscards = true;
      };
    in
    if systemDisk == dataDisk then
      throw "System and data disks must differ"
    else
      {
        disko.devices.disk = {
          system = {
            type = "disk";
            device = checkedDisk systemDisk;
            content = {
              type = "gpt";
              partitions = {
                ESP = {
                  priority = 1;
                  label = "NIXOS-ESP";
                  size = "2G";
                  type = "EF00";
                  content = {
                    type = "filesystem";
                    format = "vfat";
                    mountpoint = "/boot";
                    mountOptions = [
                      "fmask=0077"
                      "dmask=0077"
                    ];
                  };
                };
                swap = {
                  priority = 2;
                  label = "NIXOS-SWAP";
                  size = "16G";
                  type = "8200";
                  content = {
                    type = "swap";
                    randomEncryption = true;
                    priority = -1;
                    mountOptions = [ "nofail" ];
                  };
                };
                cryptroot = {
                  label = "NIXOS-CRYPTROOT";
                  size = "100%";
                  content = luks "cryptroot" (
                    btrfs "nixos" {
                      "@root" = subvolume "/";
                      "@home" = subvolume "/home";
                      "@home/.snapshots" = { };
                      "@nix" = subvolume "/nix";
                      "@var" = subvolume "/var";
                      "@log" = subvolume "/var/log";
                      "@cache" = subvolume "/var/cache";
                      "@docker" = subvolume "/var/lib/docker";
                      "@containerd" = subvolume "/var/lib/containerd";
                    }
                  );
                };
              };
            };
          };
          data = {
            type = "disk";
            device = checkedDisk dataDisk;
            content = {
              type = "gpt";
              partitions.cryptdata = {
                label = "NIXOS-CRYPTDATA";
                size = "100%";
                content =
                  (luks "cryptdata" (
                    btrfs "desktop-data" {
                      "@data" = dataSubvolume roles.dataMount;
                      "@data/.snapshots" = { };
                      "@work" = dataSubvolume roles.workMount;
                      "@work/.snapshots" = { };
                      "@games" = dataSubvolume roles.gamesMount;
                      "@vms" = dataSubvolume roles.vmImagesMount;
                    }
                  ))
                  // {
                    # Its key lives on encrypted root. Never copy it into the initrd.
                    initrdUnlock = false;
                  };
              };
            };
          };
        };
      };
}
