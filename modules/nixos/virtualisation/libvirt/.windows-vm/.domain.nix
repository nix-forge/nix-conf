# The guest's libvirt domain XML, in its installer and runtime forms.
{
  config,
  lib,
  myLib,
  pkgs,
  qemuPackage,
  validateXml,
}:
let
  workstation = config.virtualisation.libvirtWorkstation;
  cfg = workstation.windowsVm;
  inherit (import ./.layout.nix { inherit config pkgs; })
    diskPath
    isoPath
    seedIso
    primeDisk
    virtioIso
    ;
  inherit (lib) concatMapStrings;

  nvramPath = "/var/lib/libvirt/qemu/nvram/${cfg.name}_VARS.fd";
  secureBootFirmware = pkgs.OVMFFull.fd;

  networkDevices = concatMapStrings (
    networkName:
    let
      reservation = workstation.networks.${networkName}.reservations.${cfg.name};
    in
    ''
      <interface type="network">
        <mac address="${lib.toLower reservation.macAddress}"/>
        <source network="${networkName}"/>
        <model type="virtio"/>
        <driver name="vhost" queues="2"/>
      </interface>
    ''
  ) cfg.networks;

  # Keep file-backed disks on buffered I/O, matching the running desktop guest.
  # O_DIRECT can race guest buffer changes with Btrfs checksum validation.
  # writeback honors guest flushes; threads also supports buffered installer I/O.
  runtimeDiskDevices = ''
    <disk type="file" device="disk">
      <driver name="qemu" type="qcow2" cache="writeback" io="threads" discard="unmap" detect_zeroes="unmap"/>
      <source file="${diskPath}"/>
      <target dev="sda" bus="scsi" rotation_rate="1"/>
      <serial>${cfg.diskSerial}</serial>
      <boot order="1"/>
    </disk>
  '';

  installerDiskDevices = ''
    <disk type="file" device="disk">
      <driver name="qemu" type="qcow2" cache="writeback" io="threads" discard="unmap" detect_zeroes="unmap"/>
      <source file="${diskPath}"/>
      <target dev="sda" bus="sata" rotation_rate="1"/>
      <serial>${cfg.diskSerial}</serial>
      <boot order="2"/>
    </disk>
    <disk type="file" device="disk">
      <driver name="qemu" type="raw" cache="writeback" io="threads"/>
      <source file="${primeDisk}"/>
      <target dev="sde" bus="scsi"/>
      <readonly/>
    </disk>
    <disk type="file" device="cdrom">
      <driver name="qemu" type="raw"/>
      <source file="${isoPath}"/>
      <target dev="sdb" bus="sata"/>
      <readonly/>
      <boot order="1"/>
    </disk>
    <disk type="file" device="cdrom">
      <driver name="qemu" type="raw"/>
      <source file="${virtioIso}"/>
      <target dev="sdc" bus="sata"/>
      <readonly/>
    </disk>
    <disk type="file" device="cdrom">
      <driver name="qemu" type="raw"/>
      <source file="${seedIso}"/>
      <target dev="sdd" bus="sata"/>
      <readonly/>
    </disk>
  '';

  mkDomainDefinition =
    installationMode:
    let
      diskDevices = if installationMode then installerDiskDevices else runtimeDiskDevices;
    in
    pkgs.writeText "${cfg.name}-${if installationMode then "installer" else "runtime"}-domain.xml" (
      myLib.templates.renderText ./templates/domain.xml {
        cfg_name = cfg.name;
        lib_toLower_cfg_uuid = lib.toLower cfg.uuid;
        lib_toLower_cfg_generationId = lib.toLower cfg.generationId;
        toString_cfg_resources_memoryMiB = toString cfg.resources.memoryMiB;
        currentMemoryMiB = toString (
          if installationMode then cfg.resources.memoryMiB else cfg.resources.currentMemoryMiB
        );
        toString_cfg_resources_vcpus = toString cfg.resources.vcpus;
        toString_cfg_resources_cpuShares = toString cfg.resources.cpuShares;
        cfg_machine = cfg.machine;
        secureBootFirmware_firmware = secureBootFirmware.firmware;
        secureBootFirmware_variablesMs = secureBootFirmware.variablesMs;
        inherit nvramPath;
        inherit qemuPackage;
        inherit diskDevices;
        inherit networkDevices;
      }
    );

  runtimeDomainSource = mkDomainDefinition false;
  installerDomainSource = mkDomainDefinition true;

  runtimeDefinition = validateXml "domain" "${cfg.name}-runtime" runtimeDomainSource;
  installerDefinition = validateXml "domain" "${cfg.name}-installer" installerDomainSource;
in
{
  inherit runtimeDefinition installerDefinition;
}
