{
  config,
  lib,
  pkgs,
}:
let
  cfg = config.virtualisation.libvirtWorkstation;
  namePattern = import ./.name-pattern.nix;
  networkNames = builtins.attrNames cfg.networks;
  guestNames = builtins.attrNames cfg.guests;
  vfioAddresses = map (device: lib.toLower device.pciAddress) (builtins.attrValues cfg.vfio.devices);

  networkBridges = map (name: cfg.networks.${name}.bridge) networkNames;
  networkPrefixes = map (name: cfg.networks.${name}.ipv4Prefix) networkNames;
  allReservations = lib.concatMap (
    name:
    map (reservationName: {
      inherit name reservationName;
      inherit (cfg.networks.${name}.reservations.${reservationName}) address macAddress;
    }) (builtins.attrNames cfg.networks.${name}.reservations)
  ) networkNames;
  allReservationMacs = map (reservation: lib.toLower reservation.macAddress) allReservations;
  currentProfileRequirements = map (name: cfg.guests.${name}.requiredProfile) guestNames;
in
{
  assertions = [
    {
      assertion = cfg.operators == [ ] || config.security.sudo.enable;
      message = "virtualisation.libvirtWorkstation.operators are authorized through security.sudo.extraRules, which requires security.sudo.enable.";
    }
    {
      assertion = pkgs.stdenv.hostPlatform.isLinux;
      message = "virtualisation.libvirtWorkstation is implemented only for Linux hosts.";
    }
    {
      assertion = cfg.operators != [ ];
      message = "virtualisation.libvirtWorkstation.operators must name at least one local account.";
    }
    {
      # .operator-access.nix adds a group to every operator, so each name has a
      # users.users entry. An account is one that NixOS also accepts as a
      # normal or system user; low UIDs, such as root's, imply the latter.
      assertion = lib.all (
        name:
        let
          user = config.users.users.${name};
        in
        user.isNormalUser || user.isSystemUser || (user.uid != null && user.uid < 1000)
      ) cfg.operators;
      message = "Every libvirt workstation operator must name an existing local account.";
    }
    {
      assertion = cfg.networks != { };
      message = "virtualisation.libvirtWorkstation.networks must not be empty.";
    }
    {
      assertion = lib.all (name: builtins.match namePattern name != null) networkNames;
      message = "Libvirt workstation network names may contain only letters, digits, dots, underscores, and dashes.";
    }
    {
      assertion = lib.length networkBridges == lib.length (lib.unique networkBridges);
      message = "Every libvirt workstation network needs a unique bridge name.";
    }
    {
      assertion = lib.length networkPrefixes == lib.length (lib.unique networkPrefixes);
      message = "Every libvirt workstation network needs a unique IPv4 /24.";
    }
    {
      assertion = lib.all (
        name: cfg.networks.${name}.dhcp.start <= cfg.networks.${name}.dhcp.end
      ) networkNames;
      message = "Each libvirt workstation DHCP range must start at or before its end address.";
    }
    {
      assertion = lib.all (
        reservation: builtins.match namePattern reservation.reservationName != null
      ) allReservations;
      message = "DHCP reservation names may contain only letters, digits, dots, underscores, and dashes.";
    }
    {
      assertion = lib.all (
        name:
        let
          addresses = map (reservation: reservation.address) (
            builtins.attrValues cfg.networks.${name}.reservations
          );
        in
        lib.length addresses == lib.length (lib.unique addresses)
      ) networkNames;
      message = "Fixed DHCP reservation addresses must be unique within each network.";
    }
    {
      assertion = lib.all (
        reservation:
        let
          network = cfg.networks.${reservation.name};
        in
        reservation.address < network.dhcp.start || reservation.address > network.dhcp.end
      ) allReservations;
      message = "Fixed DHCP reservations must remain outside their network's dynamic range.";
    }
    {
      assertion = lib.length allReservationMacs == lib.length (lib.unique allReservationMacs);
      message = "Every declared guest network interface needs a globally unique MAC address.";
    }
    {
      assertion = lib.all (name: builtins.match namePattern name != null) guestNames;
      message = "Managed guest names may contain only letters, digits, dots, underscores, and dashes.";
    }
    {
      assertion = lib.all (
        profile: profile == null || profile == "default" || profile == cfg.vfio.specialisationName
      ) currentProfileRequirements;
      message = "A guest requiredProfile must be `default`, null, or the configured VFIO specialization.";
    }
    {
      assertion =
        !lib.elem cfg.vfio.specialisationName [
          "default"
          "configuration"
        ];
      message = "The VFIO specialization name must not be `default` or `configuration`.";
    }
    {
      assertion =
        lib.all
          (
            path:
            lib.hasPrefix "/" path
            && path != "/"
            && !lib.hasSuffix "/" path
            && !lib.hasInfix "//" path
            && !lib.elem "." (lib.splitString "/" path)
            && !lib.elem ".." (lib.splitString "/" path)
            && !lib.hasPrefix "/nix/store" path
            && path != "/tmp"
            && !lib.hasPrefix "/tmp/" path
          )
          [
            cfg.storage.root
            cfg.storage.installationMedia
          ];
      message = "Libvirt mutable storage paths must be absolute and outside /nix/store and /tmp.";
    }
    {
      assertion = cfg.storage.root != cfg.storage.installationMedia;
      message = "Guest disks and installation media must use distinct directories.";
    }
    {
      assertion =
        config.networking.nftables.enable
        && config.networking.firewall.enable
        && config.networking.firewall.backend == "nftables";
      message = "virtualisation.libvirtWorkstation requires the enabled NixOS nftables firewall for guest-to-host isolation.";
    }
    {
      assertion = !config.virtualisation.incus.enable;
      message = "Do not run Incus and the libvirt workstation on the same desktop; select one QEMU manager.";
    }
    {
      assertion = lib.all (
        bridge: !lib.elem bridge config.networking.firewall.trustedInterfaces
      ) networkBridges;
      message = "Do not place a libvirt workstation bridge in networking.firewall.trustedInterfaces.";
    }
    {
      assertion = !cfg.vfio.enable || cfg.vfio.devices != { };
      message = "VFIO requires at least one explicitly declared PCI function.";
    }
    {
      assertion = !cfg.vfio.enable || cfg.vfio.hostVideoDrivers != [ ];
      message = "VFIO requires an explicit hostVideoDrivers recovery path.";
    }
    {
      assertion = !cfg.vfio.enable || cfg.vfio.hostInitrdModules != [ ];
      message = "VFIO requires an explicit hostInitrdModules recovery path.";
    }
    {
      assertion = lib.length vfioAddresses == lib.length (lib.unique vfioAddresses);
      message = "VFIO PCI addresses must be unique.";
    }
    {
      assertion =
        cfg.vfio.enable
        || lib.all (profile: profile != cfg.vfio.specialisationName) currentProfileRequirements;
      message = "A guest cannot require the VFIO profile while that specialization is disabled.";
    }
  ];
}
