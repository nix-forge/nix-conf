{
  config,
  lib,
  pkgs,
  windowsPartitionMiB,
}:
let
  workstation = config.virtualisation.libvirtWorkstation;
  cfg = workstation.windowsVm;

  protectedAppxPackages = [
    "Microsoft.AAD.BrokerPlugin"
    "Microsoft.AccountsControl"
    "Microsoft.CloudExperienceHost"
    "Microsoft.DesktopAppInstaller"
    "Microsoft.LockApp"
    "Microsoft.MicrosoftEdge.Stable"
    "Microsoft.SecHealthUI"
    "Microsoft.ShellExperienceHost"
    "Microsoft.StartMenuExperienceHost"
    "Microsoft.StorePurchaseApp"
    "Microsoft.Windows.CloudExperienceHost"
    "Microsoft.Windows.Search"
    "Microsoft.Windows.SecHealthUI"
    "Microsoft.Windows.ShellExperienceHost"
    "Microsoft.Windows.StartMenuExperienceHost"
    "Microsoft.WindowsStore"
    "Microsoft.WindowsTerminal"
    "MicrosoftWindows.Client.CBS"
    "MicrosoftWindows.Client.Core"
    "MicrosoftWindows.Client.CoreAI"
    "MicrosoftWindows.Client.FileExp"
    "MicrosoftWindows.Client.OOBE"
    "MicrosoftWindows.Client.WebExperience"
  ];
  protectedAppxPrefixes = [
    "Microsoft.NET.Native."
    "Microsoft.UI.Xaml."
    "Microsoft.VCLibs."
    "Microsoft.WindowsAppRuntime."
  ];
  normalizedProtectedAppxPackages = map lib.toLower protectedAppxPackages;
  normalizedProtectedAppxPrefixes = map lib.toLower protectedAppxPrefixes;
  isProtectedAppxPackage =
    packageName:
    let
      normalizedPackageName = lib.toLower packageName;
    in
    lib.elem normalizedPackageName normalizedProtectedAppxPackages
    || lib.any (prefix: lib.hasPrefix prefix normalizedPackageName) normalizedProtectedAppxPrefixes;
  reservedWindowsAccountNames = [
    "administrator"
    "defaultaccount"
    "guest"
    "local service"
    "network service"
    "none"
    "system"
    "wdagutilityaccount"
  ];
  activeHoursDuration =
    if cfg.maintenance.activeHoursEnd > cfg.maintenance.activeHoursStart then
      cfg.maintenance.activeHoursEnd - cfg.maintenance.activeHoursStart
    else
      24 - cfg.maintenance.activeHoursStart + cfg.maintenance.activeHoursEnd;
in
{
  assertions = [
    {
      assertion = cfg.resources.currentMemoryMiB <= cfg.resources.memoryMiB;
      message = "windowsVm.resources.currentMemoryMiB must not exceed memoryMiB.";
    }
    {
      assertion = workstation.enable;
      message = "windowsVm requires virtualisation.libvirtWorkstation.enable.";
    }
    {
      assertion = pkgs.stdenv.hostPlatform.system == "x86_64-linux";
      message = "windowsVm currently supports an x86_64-linux KVM host only.";
    }
    {
      assertion = cfg.networks != [ ] && lib.length cfg.networks == lib.length (lib.unique cfg.networks);
      message = "windowsVm.networks must contain unique network names.";
    }
    {
      assertion = lib.all (name: builtins.hasAttr name workstation.networks) cfg.networks;
      message = "Every windowsVm network must exist in libvirtWorkstation.networks.";
    }
    {
      assertion = lib.elem cfg.managementNetwork cfg.networks;
      message = "windowsVm.managementNetwork must be one of windowsVm.networks.";
    }
    {
      assertion = (workstation.networks.${cfg.managementNetwork}.mode or null) == "isolated";
      message = "windowsVm.managementNetwork must be host-only.";
    }
    {
      assertion = lib.any (name: (workstation.networks.${name}.mode or null) == "nat") cfg.networks;
      message = "windowsVm needs one NAT network for updates and runtime egress.";
    }
    {
      assertion = lib.all (
        name: builtins.hasAttr cfg.name (workstation.networks.${name}.reservations or { })
      ) cfg.networks;
      message = "Every windowsVm network must have a reservation named after the guest.";
    }
    {
      assertion = cfg.maintenance.activeHoursStart != cfg.maintenance.activeHoursEnd;
      message = "Windows Update active-hour start and end must differ.";
    }
    {
      assertion = activeHoursDuration <= 18;
      message = "Windows Update active hours must span no more than 18 hours.";
    }
    {
      assertion = !lib.hasSuffix "." cfg.administrator.name;
      message = "windowsVm.administrator.name must not end with a period.";
    }
    {
      assertion = !lib.elem (lib.toLower cfg.administrator.name) reservedWindowsAccountNames;
      message = "windowsVm.administrator.name must not be a reserved Windows account name.";
    }
    {
      assertion = lib.toLower cfg.administrator.name != lib.toLower cfg.computerName;
      message = "The Windows administrator and computer names must differ.";
    }
    {
      assertion =
        lib.length cfg.baseline.removeAppxPackages
        == lib.length (lib.unique (map lib.toLower cfg.baseline.removeAppxPackages));
      message = "windowsVm.baseline.removeAppxPackages must not contain case-insensitive duplicates.";
    }
    {
      assertion = lib.all (
        packageName: !isProtectedAppxPackage packageName
      ) cfg.baseline.removeAppxPackages;
      message = ''
        windowsVm.baseline.removeAppxPackages contains protected security,
        shell, Store, framework, or administration infrastructure.
      '';
    }
    {
      assertion = windowsPartitionMiB >= 64236;
      message = "The Windows partition must retain at least 64,236 MiB after EFI, MSR, and recovery space.";
    }
  ];
}
