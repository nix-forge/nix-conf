{ config, lib, ... }:
let
  uplinks = import ./.uplinks.nix;
  inherit (uplinks) wired;
  sshClientCIDRs = [
    config.site.network.trustedLanCIDR
    config.site.network.wireguardVpnCIDR
  ];
in
{
  networking = {
    useDHCP = false;
    useNetworkd = true;
    # The temporary GNOME compatibility layer defaults this on. Networkd owns
    # both links and IWD owns wireless association.
    networkmanager.enable = false;
    firewall = {
      # Keep the global SSH firewall integration disabled so it cannot add a
      # public port-22 rule ahead of these source-address restrictions.
      sourceScopedRules = {
        ssh = {
          interfaces = uplinks.all;
          sources = sshClientCIDRs;
          tcpPorts = [ 22 ];
          comment = "allow SSH from trusted LAN and VPN";
        };
        ssh-ml-dsa = {
          interfaces = uplinks.all;
          sources = sshClientCIDRs;
          tcpPorts = [ config.services.sshPostQuantum.port ];
          comment = "allow ML-DSA SSH from trusted LAN and VPN";
        };
        ssh-ula = {
          interfaces = uplinks.all;
          sources = [ "fc00::/7" ];
          tcpPorts = [ 22 ];
          comment = "allow SSH from ULA networks";
        };
      };
      extraInputRules = ''
        iifname { ${uplinks.nftNames} } ip saddr ${config.site.network.trustedLanCIDR} udp sport 5353 udp dport 5353 accept comment "allow LAN mDNS replies for MacBook lookup"
        iifname { ${uplinks.nftNames} } ip6 saddr fe80::/10 udp sport 5353 udp dport 5353 accept comment "allow link-local mDNS replies for MacBook lookup"
      '';
    };

  };

  services.avahi.enable = lib.mkForce false;

  # Resolve the MacBook's Bonjour name without advertising desktop services.
  # Only the physical uplinks participate; guest bridges stay disabled.
  services.resolved.settings.Resolve.MulticastDNS = lib.mkForce "resolve";

  # Router Advertisements remain enabled for IPv6 connectivity, but ICMP
  # redirects are unnecessary and can change routing policy on a compromised LAN.
  boot.kernel.sysctl = {
    # Keep addresses on the same subnet from answering ARP on the other link.
    "net.ipv4.conf.all.arp_ignore" = 1;
    "net.ipv4.conf.all.arp_announce" = 2;
    "net.ipv4.conf.all.accept_redirects" = 0;
    "net.ipv4.conf.default.accept_redirects" = 0;
    "net.ipv4.conf.all.send_redirects" = 0;
    "net.ipv4.conf.default.send_redirects" = 0;
    "net.ipv6.conf.all.accept_redirects" = 0;
    "net.ipv6.conf.default.accept_redirects" = 0;
  };

  systemd.network = {
    enable = true;
    # PCI bus numbers, and the names derived from them, shift when an expansion
    # card is added or removed. This board has one Realtek port, so its driver
    # identifies it.
    links."10-${wired}" = {
      matchConfig = {
        Type = "ether";
        Driver = "r8169";
      };
      linkConfig = {
        NamePolicy = "";
        Name = wired;
      };
    };
    # Network clients need a usable address, but either uplink can provide it.
    # Bound their startup wait when the desktop is disconnected.
    wait-online = {
      anyInterface = true;
      timeout = 25;
      extraArgs = map (name: "--interface=${name}:routable") uplinks.all ++ [ "--ipv4" ];
    };
    networks = {
      "30-wired-networks" = {
        matchConfig.Name = wired;
        linkConfig.RequiredForOnline = "no";
        networkConfig = {
          MulticastDNS = "resolve";
          # UniFi supplies IPv4 through DHCP and IPv6 through router
          # advertisements.  Keep DHCPv6 disabled so a router advertisement
          # cannot start a second address-acquisition path unexpectedly.
          DHCP = "ipv4";
          IPv6AcceptRA = true;
          # systemd-networkd 261 can mark a link failed when adding a
          # temporary SLAAC address.  A prefix-stable RFC 7217 address keeps
          # the interface identifier private without using that path.
          IPv6PrivacyExtensions = false;
        };
        dhcpV4Config = {
          RouteMetric = 100;
          # Keep DHCP limited to addressing, routing, and DNS. Chrony owns
          # time sync; DHCP may not rename the host, install a global
          # search suffix, nor opt into a network-designated DNS resolver.
          SendHostname = false;
          UseHostname = false;
          # Blocky is the explicitly configured DNS policy point. Do not let
          # DHCP inject a per-link resolver that systemd-resolved can prefer
          # over its loopback-only Blocky upstream.
          UseDNS = false;
          UseNTP = false;
          UseDomains = "route";
          UseDNR = false;
        };
        ipv6AcceptRAConfig = {
          DHCPv6Client = false;
          RouteMetric = 100;
          Token = "prefixstable";
          UseDomains = "route";
          UseDNS = false;
          UseDNR = false;
          UseRedirect = false;
        };
      };

      "30-wireless-networks" = {
        matchConfig.WLANInterfaceType = "station";
        linkConfig.RequiredForOnline = "no";
        networkConfig = {
          MulticastDNS = "resolve";
          DHCP = "ipv4";
          IgnoreCarrierLoss = false;
          IPv6AcceptRA = true;
          IPv6PrivacyExtensions = false;
        };
        dhcpV4Config = {
          RouteMetric = 600;
          SendHostname = false;
          UseHostname = false;
          UseDNS = false;
          UseNTP = false;
          UseDomains = "route";
          UseDNR = false;
        };
        ipv6AcceptRAConfig = {
          DHCPv6Client = false;
          RouteMetric = 600;
          Token = "prefixstable";
          UseDomains = "route";
          UseDNS = false;
          UseDNR = false;
          UseRedirect = false;
        };
      };
    };
  };
}
