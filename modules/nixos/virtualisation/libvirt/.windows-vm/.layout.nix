# Where the guest's files live on the host and which accounts own them.
{ config, pkgs }:
let
  workstation = config.virtualisation.libvirtWorkstation;
  cfg = workstation.windowsVm;
in
rec {
  diskPath = "${workstation.storage.root}/${cfg.name}.qcow2";
  isoPath = "${workstation.storage.installationMedia}/${cfg.installation.isoFileName}";
  stateDirectory = "/var/lib/libvirt/workstation/${cfg.name}";
  privateDirectory = "/var/lib/libvirt/private/${cfg.name}";
  runtimeDirectory = "/run/libvirt-workstation/${cfg.name}";
  installMarker = "${stateDirectory}/installing";
  seedIso = "${runtimeDirectory}/answer.iso";
  primeDisk = "${runtimeDirectory}/virtio-prime.raw";
  # Use the immutable store object in domain XML and privileged verification.
  # /etc/libvirt/virtio-win.iso remains a convenient human-facing symlink.
  virtioIso = pkgs.virtio-win.src;
  qemuUser = "qemu-libvirtd";
  qemuGroup = "qemu-libvirtd";
  mediaInspectorUser = "windows-media";
  mediaInspectorGroup = "windows-media";
  mediaInspectionDirectory = "/var/tmp/libvirt-windows-media/${cfg.name}";
}
