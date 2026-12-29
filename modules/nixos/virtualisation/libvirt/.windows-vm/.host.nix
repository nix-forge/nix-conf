# The guest's place on the host: allowlist entry, accounts, directories and
# the oneshot that reconciles its domain.
{
  config,
  lib,
  pkgs,
  mkControl,
  libvirtUri,
  runtimeDefinition,
  installerDefinition,
  bootstrapScript,
  baselineTest,
}:
let
  workstation = config.virtualisation.libvirtWorkstation;
  cfg = workstation.windowsVm;
  inherit (import ./.layout.nix { inherit config pkgs; })
    diskPath
    stateDirectory
    privateDirectory
    runtimeDirectory
    installMarker
    qemuGroup
    mediaInspectorUser
    mediaInspectorGroup
    mediaInspectionDirectory
    ;
  inherit (lib) getExe';
  inherit (import ../../../.runtime-packages.nix pkgs) libvirtRuntimeTools;

  reconcileScript = mkControl "libvirt-windows-vm-reconcile" null "reconcile" {
    inherit (cfg) autostart;
    xmlHelper = getExe' libvirtRuntimeTools "libvirt-xml";
    inherit diskPath;
    guestName = cfg.name;
    guestUuid = lib.toLower cfg.uuid;
    inherit installMarker;
    inherit libvirtUri;
    inherit runtimeDefinition;
    virsh = getExe' config.virtualisation.libvirtd.package "virsh";
  };
in
{
  virtualisation.libvirtWorkstation.guests.${cfg.name} = {
    inherit (cfg) autostart;
    inhibitSleep = true;
    sshHost = cfg.name;
  };

  users = {
    groups = {
      windows-vm-provisioning = { };
      ${mediaInspectorGroup} = { };
    };
    users =
      lib.genAttrs workstation.operators (_: {
        extraGroups = [ "windows-vm-provisioning" ];
      })
      // {
        ${mediaInspectorUser} = {
          isSystemUser = true;
          group = mediaInspectorGroup;
          extraGroups = [ "libvirt-media" ];
          home = "/var/empty";
          description = "Unprivileged Windows installation-media inspector";
        };
      };
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/libvirt/workstation 0710 root ${qemuGroup} -"
    "d ${stateDirectory} 0710 root ${qemuGroup} -"
    "d /var/lib/libvirt/private 0710 root windows-vm-provisioning -"
    "d ${privateDirectory} 2770 root windows-vm-provisioning -"
    "d /run/libvirt-workstation 0710 root ${qemuGroup} -"
    "d ${runtimeDirectory} 0710 root ${qemuGroup} -"
    "d /var/tmp/libvirt-windows-media 0710 root ${mediaInspectorGroup} 1d"
    "d ${mediaInspectionDirectory} 0710 root ${mediaInspectorGroup} 1d"
  ];

  systemd.services.libvirt-windows-vm-setup = {
    description = "Reconcile the managed Windows libvirt domain";
    wantedBy = [ "multi-user.target" ];
    after = [ "libvirt-workstation-setup.service" ];
    before = [ "libvirt-guests.service" ];
    requires = [ "libvirt-workstation-setup.service" ];
    restartTriggers = [
      runtimeDefinition
      installerDefinition
      bootstrapScript
      baselineTest
    ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = reconcileScript;
      RemainAfterExit = true;
      UMask = "0077";
    };
  };
}
