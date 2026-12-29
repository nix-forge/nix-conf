# libvirtd and virt-manager, plus the accounts and environment they need.
{
  config,
  lib,
  pkgs,
  libvirtUri,
  qemuPackage,
}:
let
  cfg = config.virtualisation.libvirtWorkstation;
in
{
  # D-Bus can start machined during activation before socket activation
  # resumes. Make both start paths acquire the native socket first.
  systemd = {
    services.systemd-machined = {
      requires = [ "systemd-machined.socket" ];
      after = [ "systemd-machined.socket" ];
    };

    # swtpm ships its local CA state-directory rule separately from its
    # binaries. libvirt manufactures certificates as the unprivileged tss.
    tmpfiles.packages = [ config.virtualisation.libvirtd.qemu.swtpm.package ];
  };

  virtualisation = {
    libvirtd = {
      enable = true;
      allowedBridges = [ ];
      firewallBackend = "nftables";
      onBoot = "ignore";
      onShutdown = "shutdown";
      parallelShutdown = 2;
      shutdownTimeout = 180;
      sshProxy = false;

      qemu = {
        package = qemuPackage;
        runAsRoot = false;
        swtpm.enable = true;
        vhostUserPackages = [ pkgs.virtiofsd ];

        # NixOS currently disables QEMU mount namespaces because store
        # paths and device helpers need host-specific validation. Keep
        # that limitation explicit while still requiring seccomp.
        verbatimConfig = ''
          namespaces = []
          seccomp_sandbox = 1
        '';
      };

      # Resolve domain names from libvirt's own guest records without
      # enabling multicast discovery on the physical network.
      nss.enableGuest = true;
    };

    spiceUSBRedirection.enable = cfg.usbRedirection.enable;
  };

  programs.virt-manager = {
    enable = true;
    package = lib.mkDefault pkgs.virt-manager;
  };

  users = {
    groups.libvirt-media = { };
    groups.tss = { };
    users = {
      qemu-libvirtd.extraGroups = [ "libvirt-media" ];
      tss = {
        isSystemUser = true;
        group = "tss";
      };
    };
  };

  environment = {
    sessionVariables.LIBVIRT_DEFAULT_URI = libvirtUri;

    etc = {
      "libvirt-workstation/profile".text = "default\n";

      # The package exposes an unpacked driver tree. Keep its original
      # ISO at a stable path for the Windows installer.
      "libvirt/virtio-win.iso".source = pkgs.virtio-win.src;
    };
  };
}
