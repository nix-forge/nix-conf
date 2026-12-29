{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.virtualisation.libvirtWorkstation.windowsVm;

  inherit (lib) mkEnableOption mkOption types;

  uuidPattern = "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$";
  sha256Pattern = "^[0-9a-fA-F]{64}$";
  windowsNamePattern = "^[A-Za-z][A-Za-z0-9._-]{0,19}$";
  computerNamePattern = "^[A-Za-z][A-Za-z0-9-]{0,14}$";
  isoFilePattern = "^[A-Za-z0-9][A-Za-z0-9._-]*[.]iso$";
  appxPackagePattern = "^[A-Za-z0-9][A-Za-z0-9._-]*$";
in
{
  options.virtualisation.libvirtWorkstation.windowsVm = {
    enable = mkEnableOption "a declaratively defined, unattended Windows 11 libvirt guest";

    name = mkOption {
      type = types.strMatching (import ../.name-pattern.nix);
      default = "windows-runtime";
      description = "Stable libvirt domain and disk basename.";
    };

    uuid = mkOption {
      type = types.strMatching uuidPattern;
      description = "Stable libvirt and SMBIOS UUID. Never change this after Windows activation.";
    };

    generationId = mkOption {
      type = types.strMatching uuidPattern;
      description = "Stable Windows VM generation identifier used for snapshot and restore detection.";
    };

    computerName = mkOption {
      type = types.strMatching computerNamePattern;
      default = "WIN-RUNTIME";
      description = "Windows computer name, limited to the NetBIOS-compatible 15-character form.";
    };

    diskSerial = mkOption {
      type = types.strMatching "^[A-Z0-9]{4,20}$";
      default = "WINRUNTIME001";
      description = "Stable virtual system-disk serial number.";
    };

    machine = mkOption {
      type = types.strMatching "^pc-q35-[0-9]+[.][0-9]+$";
      default = "pc-q35-10.2";
      description = "Pinned QEMU machine ABI for durable Windows virtual hardware.";
    };

    autostart = mkOption {
      type = types.bool;
      default = false;
      description = "Start Windows with libvirtd after unattended recovery has been tested.";
    };

    networks = mkOption {
      type = types.listOf types.nonEmptyStr;
      description = "Ordered libvirt network names. Each must reserve this guest's stable MAC address.";
    };

    managementNetwork = mkOption {
      type = types.nonEmptyStr;
      description = "Host-only network used for the host-restricted OpenSSH rule.";
    };

    administrator = {
      name = mkOption {
        type = types.strMatching windowsNamePattern;
        default = "vmadmin";
        description = "Local administrator used for autologon, debugging, and the private runtime.";
      };

      disableUac = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Disable UAC so every process in the administrator session gets its
          full token. This intentionally removes a Windows security boundary.
        '';
      };
    };

    baseline = {
      profile = mkOption {
        type = types.enum [
          "balanced"
          "headless-runtime"
        ];
        default = "balanced";
        description = ''
          Coherent Windows policy profile. The headless-runtime profile removes
          interactive shell overhead and browser background startup while
          preserving Windows security, update, Store, and WebView components.
        '';
      };

      removeAppxPackages = mkOption {
        type = types.listOf (types.strMatching appxPackagePattern);
        default = [ ];
        description = ''
          Exact Appx DisplayName selectors to remove from installed and
          provisioned packages. This is intentionally an explicit allowlist;
          core Windows packages must not be included.
        '';
      };
    };

    installation = {
      release = mkOption {
        type = types.nonEmptyStr;
        description = "Pinned Windows release identifier represented by the ISO.";
      };

      mediaDescription = mkOption {
        type = types.nonEmptyStr;
        description = "Human-readable description of the exact Microsoft installation media.";
      };

      downloadPage = mkOption {
        type = types.strMatching "^https://.+";
        description = ''
          Stable official source page for acquiring the ISO. This is kept
          separate from short-lived or authenticated artifact URLs.
        '';
      };

      imageName = mkOption {
        type = types.nonEmptyStr;
        description = ''
          Exact /IMAGE/NAME value from install.wim or install.esd. Media
          verification fails before installation unless this image exists.
        '';
      };

      editionId = mkOption {
        type = types.nonEmptyStr;
        description = "Expected Windows CurrentVersion EditionID after installation.";
      };

      isoFileName = mkOption {
        type = types.strMatching isoFilePattern;
        default = "windows-11.iso";
        description = "Fixed filename below the libvirt installation-media directory.";
      };

      msdlPackage = lib.mkPackageOption pkgs "msdl-cli" {
        extraDescription = "Nixpkgs does not ship it; the nixpkgs-personal overlay does.";
      };

      isoProductId = mkOption {
        type = types.strMatching "^[0-9]+$";
        description = "Microsoft consumer ISO product ID selected by the pinned link resolver.";
      };

      isoLanguage = mkOption {
        type = types.nonEmptyStr;
        description = "Microsoft consumer ISO language label used by the link resolver.";
      };

      isoSha256 = mkOption {
        type = types.strMatching sha256Pattern;
        description = ''
          Exact SHA-256 published by Microsoft for the selected ISO. The
          installer refuses any staged media whose bytes do not match it.
        '';
      };

      locale = mkOption {
        type = types.strMatching "^[a-z]{2}-[A-Z]{2}$";
        default = "en-US";
        description = "Windows Setup locale.";
      };

      timeZone = mkOption {
        type = types.nonEmptyStr;
        default = "UTC";
        description = "Windows time-zone identifier.";
      };
    };

    resources = {
      vcpus = mkOption {
        type = types.ints.between 2 16;
        default = 4;
        description = "Unpinned virtual CPUs. Idle vCPUs consume no dedicated host core.";
      };

      memoryMiB = mkOption {
        type = types.ints.between 4096 24576;
        default = 8192;
        description = "Guest memory ceiling in MiB.";
      };

      currentMemoryMiB = mkOption {
        type = types.ints.between 4096 24576;
        default = cfg.resources.memoryMiB;
        defaultText = lib.literalExpression "config.virtualisation.libvirtWorkstation.windowsVm.resources.memoryMiB";
        description = ''
          Runtime guest allocation in MiB, at most memoryMiB. Changes stage the
          persistent definition for the next guest start; they do not balloon a
          running guest. Installation uses the full ceiling. A smaller value
          needs guest workload measurements: Windows ballooning does not
          guarantee automatic growth when the guest runs short of memory.
        '';
      };

      diskSizeGiB = mkOption {
        type = types.ints.between 64 1024;
        default = 128;
        description = "Sparse qcow2 virtual disk capacity in GiB.";
      };

      cpuShares = mkOption {
        type = types.ints.between 2 262144;
        default = 512;
        description = "Relative libvirt CPU shares; unused host CPU remains available to the guest.";
      };
    };

    maintenance = {
      activeHoursStart = mkOption {
        type = types.ints.between 0 23;
        default = 5;
        description = "Start of Windows Update active hours.";
      };

      activeHoursEnd = mkOption {
        type = types.ints.between 0 23;
        default = 23;
        description = "End of Windows Update active hours.";
      };
    };
  };
}
