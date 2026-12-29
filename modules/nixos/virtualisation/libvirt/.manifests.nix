# Renders the declared workstation into the files the runtime helpers consume.
{
  config,
  lib,
  myLib,
  pkgs,
  validateXml,
}:
let
  cfg = config.virtualisation.libvirtWorkstation;
  inherit (lib) concatMapStrings optionalString;
  networkNames = builtins.attrNames cfg.networks;
  guestNames = builtins.attrNames cfg.guests;
  vfioDeviceNames = builtins.attrNames cfg.vfio.devices;

  rawNetworkDefinitions = lib.mapAttrs (
    name: network:
    pkgs.writeText "libvirt-${name}-network.xml" (
      myLib.templates.renderText ./templates/network.xml {
        inherit name;
        optionalString_network_mode_nat_forward_mode_nat_nat_port_st =
          optionalString (network.mode == "nat")
            ''
              <forward mode="nat">
                <nat>
                  <port start="1024" end="65535"/>
                </nat>
              </forward>
            '';
        network_bridge = network.bridge;
        optionalString_network_isolateGuests_port_isolated_yes = optionalString network.isolateGuests ''<port isolated="yes"/>'';
        network_domain = network.domain;
        network_ipv4Prefix = network.ipv4Prefix;
        toString_network_dhcp_start = toString network.dhcp.start;
        toString_network_dhcp_end = toString network.dhcp.end;
        concatMapStrings_reservationName_let_reservation_network_res = concatMapStrings (
          reservationName:
          let
            reservation = network.reservations.${reservationName};
          in
          ''<host mac="${lib.toLower reservation.macAddress}" name="${reservationName}" ip="${network.ipv4Prefix}.${toString reservation.address}"/>''
        ) (builtins.attrNames network.reservations);
      }
    )
  ) cfg.networks;

  networkDefinitions = lib.mapAttrs (
    name: source: validateXml "network" "libvirt-${name}" source
  ) rawNetworkDefinitions;

  rawStoragePoolDefinition = pkgs.writeText "libvirt-${cfg.storage.poolName}-storage-pool.xml" (
    myLib.templates.renderText ./templates/storage-pool.xml {
      cfg_storage_poolName = cfg.storage.poolName;
      if_cfg_storage_nocow_then_no_else_yes = if cfg.storage.nocow then "no" else "yes";
      cfg_storage_root = cfg.storage.root;
      toString_config_ids_gids_qemu_libvirtd = toString config.ids.gids.qemu-libvirtd;
    }
  );
  storagePoolDefinition =
    validateXml "storagepool" "libvirt-${cfg.storage.poolName}"
      rawStoragePoolDefinition;

  networkManifest = pkgs.writeText "libvirt-workstation-networks.tsv" (
    concatMapStrings (
      name:
      let
        network = cfg.networks.${name};
      in
      "${name}\t${network.bridge}\t${network.ipv4Prefix}.0/24\t${networkDefinitions.${name}}\n"
    ) networkNames
  );

  guestManifest = pkgs.writeText "libvirt-workstation-guests.tsv" (
    concatMapStrings (
      name:
      let
        guest = cfg.guests.${name};
        valueOrDash = value: if value == null then "-" else value;
      in
      "${name}\t${valueOrDash guest.sshHost}\t${valueOrDash guest.exclusiveGroup}\t${valueOrDash guest.requiredProfile}\t${
        if guest.autostart then "1" else "0"
      }\t${if guest.inhibitSleep then "1" else "0"}\n"
    ) guestNames
  );

  vfioDeviceManifest = pkgs.writeText "libvirt-workstation-vfio-devices.tsv" (
    concatMapStrings (
      name:
      let
        device = cfg.vfio.devices.${name};
      in
      "${name}\t${lib.toLower device.pciAddress}\t${lib.toLower device.vendorDeviceId}\t${toString device.iommuGroup}\n"
    ) vfioDeviceNames
  );
in
{
  inherit
    networkManifest
    storagePoolDefinition
    guestManifest
    vfioDeviceManifest
    ;
}
