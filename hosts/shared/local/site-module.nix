{ lib, ... }:
let
  inherit (lib) mkOption types;
  fact = type: description: mkOption { inherit type description; };
in
{
  options.site.keys = mkOption {
    internal = true;
    readOnly = true;
    type = types.lazyAttrsOf (types.lazyAttrsOf types.path);
    description = "Public SSH key files, by the machine holding the private half.";
  };

  options.site.timeZone = fact types.str "Time zone the machines of this site are in.";

  options.site.network = mkOption {
    internal = true;
    readOnly = true;
    description = "Shared network inventory for the selected site's local configuration.";
    type = types.submodule {
      options = {
        homelabDomain = fact types.str "DNS domain of the homelab services.";
        desktopTrustedAddress = fact types.str "Reserved IPv4 address of the desktop on the trusted LAN.";
        postQuantumSshPort = fact types.port "TCP port for managed ML-DSA SSH.";
        sshKeyExchange = fact types.str "Key exchange algorithm pinned between managed SSH peers.";
        t3code = {
          serverPort = fact types.port "Loopback port of each managed T3 Code backend.";
          macbookForwardPort = fact types.port "Desktop loopback port forwarding to the MacBook T3 Code backend.";
        };
        macbook = {
          localHostName = fact types.str "Local hostname of the MacBook.";
          mdnsName = fact types.str "Multicast DNS name derived from the MacBook's local hostname.";
        };
        trustedLanCIDR = fact types.str "IPv4 CIDR of the trusted LAN.";
        wireguardVpnCIDR = fact types.str "IPv4 CIDR of the WireGuard VPN.";
        personalVpnClientCIDRs = fact (types.listOf types.str) "WireGuard peers allowed to use the static homelab sites.";
        iotVlanId = fact (types.ints.between 1 4094) "VLAN identifier of the IoT network.";
        raspberryPi = {
          serverAddress = fact types.str "Reserved IPv4 address of the Raspberry Pi.";
          httpsSites = fact (types.listOf types.str) "Names of the HTTPS sites below the homelab domain.";
          adminClientCIDRs = fact (types.listOf types.str) "Client networks allowed to administer the Raspberry Pi.";
        };
      };
    };
  };

  config.site = {
    keys = import ./keys;
    timeZone = "America/Los_Angeles";
    network = import ./network-topology.nix;
  };
}
