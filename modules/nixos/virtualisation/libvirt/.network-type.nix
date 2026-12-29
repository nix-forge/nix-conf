# One private libvirt network and its fixed DHCP leases.
{ lib, namePattern }:
let
  inherit (lib) mkOption types;

  bridgePattern = "^[A-Za-z0-9][A-Za-z0-9_.-]{0,14}$";
  # The low nibble of the first octet must be 2, 6, a, or e: locally
  # administered and unicast. This avoids colliding with real NIC OUIs.
  macAddressPattern = "^[0-9a-fA-F][26aAeE](:[0-9a-fA-F]{2}){5}$";
  ipv4Octet = "(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])";
  privateIpv4PrefixPattern = "^(10[.]${ipv4Octet}[.]${ipv4Octet}|172[.](1[6-9]|2[0-9]|3[01])[.]${ipv4Octet}|192[.]168[.]${ipv4Octet})$";

  reservationModule = types.submodule {
    options = {
      macAddress = mkOption {
        type = types.strMatching macAddressPattern;
        example = "52:54:00:12:30:10";
        description = "Stable, locally administered guest interface MAC address.";
      };

      address = mkOption {
        type = types.ints.between 2 254;
        example = 10;
        description = "Final octet of this guest's fixed address on the network.";
      };
    };
  };
in
types.submodule (
  { name, ... }: {
    options = {
      mode = mkOption {
        type = types.enum [
          "isolated"
          "nat"
        ];
        default = "nat";
        description = "Whether this network is host-only or has outbound NAT.";
      };

      bridge = mkOption {
        type = types.strMatching bridgePattern;
        default = "virbr-${name}";
        description = "Linux bridge name. Linux interface names are limited to 15 characters.";
      };

      ipv4Prefix = mkOption {
        type = types.strMatching privateIpv4PrefixPattern;
        example = "192.168.122";
        description = "First three octets of this RFC 1918 private /24 subnet.";
      };

      domain = mkOption {
        type = types.strMatching namePattern;
        default = "${name}.vm.internal";
        description = "Local DNS domain advertised by libvirt's DNS service.";
      };

      dhcp = {
        start = mkOption {
          type = types.ints.between 2 254;
          default = 100;
          description = "First dynamic DHCP address in the /24.";
        };

        end = mkOption {
          type = types.ints.between 2 254;
          default = 199;
          description = "Last dynamic DHCP address in the /24.";
        };
      };

      reservations = mkOption {
        type = types.attrsOf reservationModule;
        default = { };
        example.linux-dev = {
          macAddress = "52:54:00:12:30:10";
          address = 10;
        };
        description = "Fixed DHCP leases keyed by guest DNS name.";
      };

      isolateGuests = mkOption {
        type = types.bool;
        default = true;
        description = "Prevent guests on this libvirt network from directly talking to one another.";
      };

      hostTcpPorts = mkOption {
        type = types.listOf types.port;
        default = [ ];
        example = [ 22 ];
        description = "Additional TCP ports guests on this network may reach on the host.";
      };

      hostUdpPorts = mkOption {
        type = types.listOf types.port;
        default = [ ];
        description = "Additional UDP ports guests on this network may reach on the host.";
      };

      allowHostPing = mkOption {
        type = types.bool;
        default = true;
        description = "Allow IPv4 ICMP echo requests from this network to the host bridge address.";
      };

      allowPrivateEgress = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Allow a NAT guest to initiate connections to private, shared,
          link-local, multicast, and reserved IPv4 destinations. Public
          internet egress remains available when this is false.
        '';
      };
    };
  }
)
