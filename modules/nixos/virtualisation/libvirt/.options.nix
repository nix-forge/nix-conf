{ lib, ... }:
let
  inherit (lib) mkEnableOption mkOption types;

  namePattern = import ./.name-pattern.nix;
  pciAddressPattern = "^[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}[.][0-7]$";
  pciIdPattern = "^[0-9a-fA-F]{4}:[0-9a-fA-F]{4}$";
  mutablePathPattern = "^/[A-Za-z0-9._+/-]+$";

  networkModule = import ./.network-type.nix { inherit lib namePattern; };

  guestModule = types.submodule {
    options = {
      autostart = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Start this domain with libvirtd. Keep this false on an interactive
          workstation; enabling it is appropriate only after unattended boot,
          shutdown, update, and recovery tests pass.
        '';
      };

      inhibitSleep = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Hold a systemd-logind sleep inhibitor while this domain is active.
          Use this for guests whose network availability must not be silently
          interrupted by workstation idle-suspend policy.
        '';
      };

      sshHost = mkOption {
        type = types.nullOr (types.strMatching namePattern);
        default = null;
        example = "linux-dev";
        description = ''
          Existing OpenSSH alias used by `vm ssh`. Keep this null until the
          guest has a unique key and a pinned host-key entry.
        '';
      };

      exclusiveGroup = mkOption {
        type = types.nullOr (types.strMatching namePattern);
        default = null;
        example = "heavy";
        description = ''
          Optional local scheduling group. The `vm start` command refuses to
          start a guest while another allowlisted guest in this group is active.
        '';
      };

      requiredProfile = mkOption {
        type = types.nullOr (types.strMatching namePattern);
        default = null;
        example = "windows-vfio";
        description = ''
          Boot profile required to start this guest. Libvirt's QEMU hook also
          enforces this guard when a graphical manager bypasses the `vm` CLI.
        '';
      };
    };
  };

  vfioDeviceModule = types.submodule {
    options = {
      pciAddress = mkOption {
        type = types.strMatching pciAddressPattern;
        example = "0000:01:00.0";
        description = "Full PCI address of this function.";
      };

      vendorDeviceId = mkOption {
        type = types.strMatching pciIdPattern;
        example = "10de:2786";
        description = "Lower- or upper-case PCI vendor and device ID used by vfio-pci.";
      };

      iommuGroup = mkOption {
        type = types.ints.unsigned;
        example = 12;
        description = "Expected IOMMU group, rechecked by `vm doctor` before use.";
      };
    };
  };
in
{
  options.virtualisation.libvirtWorkstation = {
    enable = mkEnableOption ''
      a hardened libvirt/QEMU development workstation with declarative private
      networks, managed storage, a narrow VM lifecycle CLI, and virt-manager
    '';

    operators = mkOption {
      type = types.listOf types.nonEmptyStr;
      default = [ ];
      example = [ "alice" ];
      description = ''
        Existing local accounts allowed to use the allowlisted `vm` lifecycle
        command and write installation media. This does not grant membership in
        libvirtd, kvm, disk, or a VFIO group.
      '';
    };

    emulateAarch64 = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Install full-system QEMU so this host can emulate trusted AArch64
        guests. Cross-ISA TCG is slow and is not a supported security boundary.
      '';
    };

    networks = mkOption {
      type = types.attrsOf networkModule;
      default = {
        development = {
          mode = "nat";
          bridge = "virbr-dev";
          ipv4Prefix = "192.168.122";
          domain = "vm.internal";
        };
      };
      description = ''
        Private libvirt networks reconciled at boot. Existing networks are
        updated persistently but never restarted while guests may be using them.
      '';
    };

    storage = {
      poolName = mkOption {
        type = types.strMatching namePattern;
        default = "default";
        description = "Name of the managed directory storage pool.";
      };

      root = mkOption {
        type = types.strMatching mutablePathPattern;
        default = "/var/lib/libvirt/images";
        description = "Absolute directory containing mutable guest disks.";
      };

      installationMedia = mkOption {
        type = types.strMatching mutablePathPattern;
        default = "/var/lib/libvirt/boot";
        description = "Absolute directory where operators may stage trusted ISO images.";
      };

      nocow = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Set the NOCOW directory attribute for newly created images. Enable
          this only when the storage filesystem supports it, such as Btrfs.
        '';
      };
    };

    guests = mkOption {
      type = types.attrsOf guestModule;
      default = { };
      example = {
        linux-dev = {
          sshHost = "linux-dev";
          exclusiveGroup = "heavy";
        };
      };
      description = ''
        Existing libvirt domain names exposed to the routine `vm` command.
        This is a lifecycle allowlist, not domain XML or mutable disk state.
      '';
    };

    usbRedirection.enable = mkEnableOption ''
      SPICE USB redirection. It installs a privileged helper that lets VM
      operators access arbitrary USB devices, so it remains opt-in
    '';

    vfio = {
      enable = mkEnableOption ''
        a reboot-selected VFIO boot specialization for explicitly declared PCI functions
      '';

      specialisationName = mkOption {
        type = types.strMatching namePattern;
        default = "windows-vfio";
        description = "Boot specialization name and runtime profile marker.";
      };

      devices = mkOption {
        type = types.attrsOf vfioDeviceModule;
        default = { };
        description = ''
          Every PCI function in each passed IOMMU group. These host-local facts
          are checked at runtime before a guarded guest starts.
        '';
      };

      hostVideoDrivers = mkOption {
        type = types.listOf types.nonEmptyStr;
        default = [ ];
        example = [ "amdgpu" ];
        description = "Display drivers retained by the NixOS host in the VFIO specialization.";
      };

      hostInitrdModules = mkOption {
        type = types.listOf types.nonEmptyStr;
        default = [ ];
        example = [ "amdgpu" ];
        description = "Host display modules loaded before VFIO in the specialization initrd.";
      };

      blacklistedModules = mkOption {
        type = types.listOf types.nonEmptyStr;
        default = [ ];
        example = [
          "nouveau"
          "nvidia"
          "nvidia_drm"
          "nvidia_modeset"
          "nvidia_uvm"
        ];
        description = "Host drivers prevented from claiming the passed device functions.";
      };

    };
  };
}
