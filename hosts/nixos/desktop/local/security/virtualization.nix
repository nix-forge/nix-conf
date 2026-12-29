{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (import ../storage/.storage-roles.nix) dataMount vmImagesMount vmMediaDirectory;
  oppositeSystem = if pkgs.stdenv.hostPlatform.isAarch64 then "x86_64-linux" else "aarch64-linux";
in
{
  # Cross builds can execute target programs without a resident ARM VM.
  # Keep the binfmt module's interpreter sandbox paths, but do not advertise
  # an emulated compiler worker to Nix. i686 runs natively on this host.
  boot.binfmt.emulatedSystems = [ oppositeSystem ];
  nix.settings.extra-platforms = lib.mkForce (
    lib.optional pkgs.stdenv.hostPlatform.isx86_64 "i686-linux"
  );

  # Fetch the Pi boot bundle from the board vendor's signed cache before
  # considering source builds. This is an explicit host-wide trust choice.
  nix.caches.raspberry-pi.enable = true;

  security = {
    # Native browser and development sandboxes need user namespaces.
    # Keeping this security facility available does not enable an OCI runtime.
    allowUserNamespaces = true;

    virtualisation.flushL1DataCache = null;
  };

  # A missing data SSD must leave installer media unavailable while the system
  # still boots. Automount also blocks writes into the unmounted legacy path.
  fileSystems."/var/lib/libvirt/boot" = {
    device = vmMediaDirectory;
    fsType = "none";
    options = [
      "bind"
      "nofail"
      "x-systemd.automount"
      "x-systemd.requires-mounts-for=${dataMount}"
    ];
  };

  virtualisation.libvirtWorkstation = {
    enable = true;
    operators = [ config.system.primaryUser ];

    # Full-system AArch64 emulation is unnecessary for package builds. Keep
    # libvirt on the native KVM-only QEMU package.
    emulateAarch64 = false;

    # Keep a stable host-only management path separate from optional egress.
    # Neither subnet overlaps the desktop's trusted LAN.
    networks = {
      dev-mgmt = {
        mode = "isolated";
        bridge = "virbr-mgmt";
        ipv4Prefix = "192.168.123";
        domain = "mgmt.vm.internal";
      };

      dev-nat = {
        mode = "nat";
        bridge = "virbr-nat";
        # Avoid libvirt's conventional 192.168.122.0/24 default network so a
        # stale or manually created `default` network cannot collide.
        ipv4Prefix = "192.168.124";
        domain = "egress.vm.internal";
      };
    };

    # Keep checksums and compression for new VM images on encrypted Btrfs.
    storage = {
      # Prefer the desktop role to the generic option default. Consumers can
      # still supply a normal or mkDefault override.
      root = lib.mkOverride 1490 vmImagesMount;
      nocow = false;
    };

    # Do not install the privileged SPICE USB helper until a guest needs a
    # specific device and the host's USBGuard policy has been reviewed.
    usbRedirection.enable = false;
  };

  # User services need these cgroup-v2 controllers
  # to enforce their CPU, I/O, memory and process limits.
  systemd.services."user@".serviceConfig.Delegate = "cpu cpuset io memory pids";
}
