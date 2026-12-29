# The reboot-selected boot specialization that hands PCI functions to vfio-pci.
{ config, lib }:
let
  cfg = config.virtualisation.libvirtWorkstation;
  inherit (lib) concatStringsSep mkMerge;
  normalizedVfioIds = lib.unique (
    map (device: lib.toLower device.vendorDeviceId) (builtins.attrValues cfg.vfio.devices)
  );
  vfioIdArgument = concatStringsSep "," normalizedVfioIds;
in
{
  specialisation.${cfg.vfio.specialisationName}.configuration = mkMerge [
    {
      system.nixos.tags = [ cfg.vfio.specialisationName ];
      environment.etc."libvirt-workstation/profile".text = lib.mkForce "${cfg.vfio.specialisationName}\n";

      services.xserver.videoDrivers = lib.mkForce cfg.vfio.hostVideoDrivers;

      # Load the recovery display first, then bind the complete selected
      # groups before a host graphics or audio driver can claim them.
      boot = {
        initrd.kernelModules = lib.mkBefore (
          cfg.vfio.hostInitrdModules
          ++ [
            "vfio"
            "vfio_iommu_type1"
            "vfio_pci"
          ]
        );
        kernelModules = [
          "vfio"
          "vfio_iommu_type1"
          "vfio_pci"
        ];
        blacklistedKernelModules = cfg.vfio.blacklistedModules;
        kernelParams = [ "vfio-pci.ids=${vfioIdArgument}" ];
      };
    }
  ];
}
