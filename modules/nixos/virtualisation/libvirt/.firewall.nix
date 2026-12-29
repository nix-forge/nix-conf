# Guest-to-host filtering and non-public egress restrictions per network.
{ config, lib }:
let
  cfg = config.virtualisation.libvirtWorkstation;
  inherit (lib)
    concatMapStrings
    concatStringsSep
    mkIf
    optionalString
    ;
  networkNames = builtins.attrNames cfg.networks;

  firewallRules = concatMapStrings (
    name:
    let
      network = cfg.networks.${name};
      tcpPorts = [ 53 ] ++ network.hostTcpPorts;
      udpPorts = [
        53
        67
      ]
      ++ network.hostUdpPorts;
      portSet = ports: concatStringsSep ", " (map toString (lib.unique ports));
    in
    ''
      iifname "${network.bridge}" tcp dport { ${portSet tcpPorts} } accept comment "allow reviewed ${name} guest-to-host TCP"
      iifname "${network.bridge}" udp dport { ${portSet udpPorts} } accept comment "allow reviewed ${name} guest-to-host UDP"
      ${optionalString network.allowHostPing ''iifname "${network.bridge}" icmp type echo-request accept comment "allow ${name} guest diagnostics"''}
      iifname "${network.bridge}" drop comment "isolate ${name} guests from host services"
    ''
  ) networkNames;
  restrictedIpv4Destinations = concatStringsSep ", " [
    "0.0.0.0/8"
    "10.0.0.0/8"
    "100.64.0.0/10"
    "127.0.0.0/8"
    "169.254.0.0/16"
    "172.16.0.0/12"
    "192.0.0.0/24"
    "192.0.2.0/24"
    "192.88.99.0/24"
    "192.168.0.0/16"
    "198.18.0.0/15"
    "198.51.100.0/24"
    "203.0.113.0/24"
    "224.0.0.0/4"
    "240.0.0.0/4"
  ];
  privateEgressRules = concatMapStrings (
    name:
    let
      network = cfg.networks.${name};
    in
    optionalString (network.mode == "nat" && !network.allowPrivateEgress) ''
      iifname "${network.bridge}" ip daddr { ${restrictedIpv4Destinations} } counter drop comment "block ${name} guest egress to non-public IPv4"
    ''
  ) networkNames;
in
{
  # Libvirt owns forwarding and NAT. The host firewall allows only the
  # network's DHCP/DNS service, optional diagnostics, and ports named by
  # this module before rejecting all other guest-to-host traffic.
  networking.firewall.extraInputRules = lib.mkBefore firewallRules;

  # This early forward hook only issues terminal drop verdicts. Traffic
  # that passes it continues into libvirt's own forwarding/NAT chains.
  networking.nftables.tables.libvirt-workstation-egress = mkIf (privateEgressRules != "") {
    family = "inet";
    content = ''
      chain restrict-forward {
        type filter hook forward priority -10; policy accept;
        ${privateEgressRules}
      }
    '';
  };
}
