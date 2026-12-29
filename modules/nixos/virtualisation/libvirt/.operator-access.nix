# What operators get: ISO staging rights (the media directory is created in
# .setup.nix), the `vm` CLI, its narrow sudo rule and the VM tools.
{
  config,
  lib,
  myLib,
  pkgs,
  mkControl,
  libvirtUri,
  profileMarker,
  qemuPackage,
  guestManifest,
  networkManifest,
  vfioDeviceManifest,
}:
let
  cfg = config.virtualisation.libvirtWorkstation;
  inherit (lib) getExe getExe' optionals;
  inherit (import ../../.runtime-packages.nix pkgs) libvirtRuntimeTools;
  writeShellApplication = myLib.writers.writeShellApplication { inherit pkgs; };

  privilegedControl = mkControl "libvirt-workstation-control" "libexec" "control" {
    inherit (cfg) emulateAarch64;
    findmnt = getExe' pkgs.util-linux "findmnt";
    inherit guestManifest;
    iommuEnabled = cfg.vfio.enable;
    ip = getExe' pkgs.iproute2 "ip";
    inherit libvirtUri;
    lsattr = getExe' pkgs.e2fsprogs "lsattr";
    inherit networkManifest;
    poolName = cfg.storage.poolName;
    poolPath = cfg.storage.root;
    inherit profileMarker;
    ps = getExe' pkgs.procps "ps";
    qemuAarch64 = "${qemuPackage}/bin/qemu-system-aarch64";
    ss = getExe' pkgs.iproute2 "ss";
    storageNocow = cfg.storage.nocow;
    systemctl = getExe' pkgs.systemd "systemctl";
    systemdEscape = getExe' pkgs.systemd "systemd-escape";
    inherit vfioDeviceManifest;
    vfioEnabled = cfg.vfio.enable;
    vfioProfile = cfg.vfio.specialisationName;
    virsh = getExe' config.virtualisation.libvirtd.package "virsh";
    virtHostValidate = getExe' config.virtualisation.libvirtd.package "virt-host-validate";
    xmlHelper = getExe' libvirtRuntimeTools "libvirt-xml";
  };

  vmCli = mkControl "vm" "bin" "vm" {
    inherit guestManifest;
    privilegedControl = "${privilegedControl}/libexec/libvirt-workstation-control";
    ssh = getExe pkgs.openssh;
    # Store binaries cannot carry setuid permissions; use the NixOS wrapper.
    sudo = "${config.security.wrapperDir}/sudo";
    virtManager = getExe config.programs.virt-manager.package;
  };

  hostAudit = writeShellApplication {
    name = "virt-host-audit";
    text = ''
      exec ${getExe' vmCli "vm"} doctor "$@"
    '';
  };
in
{
  environment.systemPackages = [
    hostAudit
    vmCli
    pkgs.guestfs-tools
    pkgs.libosinfo
    pkgs.osinfo-db
    pkgs.virtnbdbackup
    pkgs.virt-viewer
  ]
  ++ optionals cfg.vfio.enable [ pkgs.looking-glass-client ];

  # This group can stage ISO files but cannot open the libvirt
  # management socket or host devices.
  users.users = lib.genAttrs cfg.operators (_: {
    extraGroups = [ "libvirt-media" ];
  });

  # Operators may invoke only this immutable, allowlist-validating
  # helper without a password. It does not accept XML, paths, shell code,
  # force-stop, delete, or arbitrary virsh subcommands.
  security.sudo.extraRules = map (operator: {
    users = [ operator ];
    commands = [
      {
        command = "${privilegedControl}/libexec/libvirt-workstation-control";
        options = [
          "NOPASSWD"
          "NOSETENV"
        ];
      }
    ];
  }) cfg.operators;
}
