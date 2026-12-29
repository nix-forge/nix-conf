# Storage directories and the oneshot that reconciles networks and the pool.
{
  config,
  lib,
  pkgs,
  mkControl,
  libvirtUri,
  guestManifest,
  networkManifest,
  storagePoolDefinition,
}:
let
  cfg = config.virtualisation.libvirtWorkstation;
  inherit (lib) getExe' optionals;
  inherit (import ../../.runtime-packages.nix pkgs) libvirtRuntimeTools;

  workstationSetup = mkControl "libvirt-workstation-setup" null "setup" {
    inherit guestManifest;
    inherit libvirtUri;
    inherit networkManifest;
    xmlHelper = getExe' libvirtRuntimeTools "libvirt-xml";
    poolDefinition = storagePoolDefinition;
    poolName = cfg.storage.poolName;
    poolPath = cfg.storage.root;
    rm = getExe' pkgs.coreutils "rm";
    virsh = getExe' config.virtualisation.libvirtd.package "virsh";
  };
in
{
  systemd = {
    tmpfiles.rules = [
      "d ${cfg.storage.root} 0710 root qemu-libvirtd -"
    ]
    # The automount creates its own mount point. Ownership and mode belong
    # to the backing filesystem in this case.
    ++ optionals (
      !(builtins.elem "x-systemd.automount" (
        config.fileSystems.${cfg.storage.installationMedia}.options or [ ]
      ))
    ) [ "d ${cfg.storage.installationMedia} 2770 root libvirt-media -" ]
    ++ optionals cfg.storage.nocow [
      # The directory attribute affects files created after it is set. The
      # audit warns about pre-existing images that remain copy-on-write.
      "h ${cfg.storage.root} - - - - +C"
    ];

    services.libvirt-workstation-setup = {
      description = "Reconcile development libvirt networks and storage";
      wantedBy = [ "multi-user.target" ];
      after = [ "libvirtd.service" ];
      before = [ "libvirt-guests.service" ];
      requires = [ "libvirtd.service" ];
      restartTriggers = [
        networkManifest
        storagePoolDefinition
        guestManifest
      ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = workstationSetup;
        RemainAfterExit = true;
        UMask = "0077";
      };
    };
  };
}
