{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  cfg = config.virtualisation.libvirtWorkstation;
  inherit (lib) mkIf mkMerge;

  libvirtUri = "qemu:///system";
  profileMarker = "/etc/libvirt-workstation/profile";
  qemuPackage = if cfg.emulateAarch64 then pkgs.qemu else pkgs.qemu_kvm;

  inherit
    (import ./.artifacts.nix {
      inherit lib myLib pkgs;
      libvirtPackage = config.virtualisation.libvirtd.package;
    })
    mkControl
    validateXml
    ;
  inherit
    (import ./.manifests.nix {
      inherit
        config
        lib
        myLib
        pkgs
        validateXml
        ;
    })
    networkManifest
    storagePoolDefinition
    guestManifest
    vfioDeviceManifest
    ;
in
{
  imports = [
    ./.options.nix
    ./.windows-vm
  ];

  # The parts are merged here, not imported, so that their list definitions keep
  # this module's place in the merge order of the whole system.
  config = mkIf cfg.enable (mkMerge [
    (import ./.assertions.nix { inherit config lib pkgs; })
    (import ./.daemon.nix {
      inherit
        config
        lib
        pkgs
        libvirtUri
        qemuPackage
        ;
    })
    (import ./.firewall.nix { inherit config lib; })
    (import ./.operator-access.nix {
      inherit
        config
        lib
        myLib
        pkgs
        mkControl
        libvirtUri
        profileMarker
        qemuPackage
        guestManifest
        networkManifest
        vfioDeviceManifest
        ;
    })
    (import ./.setup.nix {
      inherit
        config
        lib
        pkgs
        mkControl
        libvirtUri
        guestManifest
        networkManifest
        storagePoolDefinition
        ;
    })
    (import ./.qemu-hooks.nix {
      inherit
        config
        lib
        myLib
        pkgs
        mkControl
        guestManifest
        vfioDeviceManifest
        profileMarker
        ;
    })
    (mkIf cfg.vfio.enable (import ./.vfio.nix { inherit config lib; }))
  ]);
}
