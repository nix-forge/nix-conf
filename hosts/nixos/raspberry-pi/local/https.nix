{ config, lib, ... }:
let
  domain = config.site.network.homelabDomain;
  allowedClientCIDRs = config.site.network.raspberryPi.adminClientCIDRs;
  acmeResolverAddress = "127.0.0.1";
  acmeResolverPort = 5335;
in
{
  imports = [ ../../../shared/local/homelab-acme.nix ];

  homelab.operations.lanHttps = {
    enable = true;
    inherit domain;
    certificateHost = domain;
    listenAddresses = [
      "127.0.0.1"
      config.site.network.raspberryPi.serverAddress
    ];
    allowedCIDRs = [ "127.0.0.0/8" ] ++ allowedClientCIDRs;
  };

  security.acme = {
    acceptTerms = true;
    certs.${domain} = {
      credentialFiles.CF_DNS_API_TOKEN_FILE = config.nixSeal.secrets.cloudflare-dns-token.path;
      dnsResolver = "${acmeResolverAddress}:${toString acmeResolverPort}";
    };
  };

  # The gateway serves the private application DNS view. ACME must check the
  # public TXT record through a resolver isolated from that view.
  services.dnsproxy = {
    enable = true;
    package = config.system.packageBuild.pkgs.dnsproxy;
    settings = {
      listen-addrs = [ acmeResolverAddress ];
      listen-ports = [ acmeResolverPort ];
      upstream = [ "https://cloudflare-dns.com/dns-query" ];
    };
  };

  systemd.services."acme-order-renew-${domain}" = {
    requires = [
      "dnsproxy.service"
      "nix-seal.service"
    ];
    after = [
      "dnsproxy.service"
      "network-online.target"
      "nix-seal.service"
    ];
    wants = [ "network-online.target" ];
  };

  services.nginx = {
    recommendedGzipSettings = true;
    recommendedOptimisation = true;
    recommendedProxySettings = true;
    recommendedTlsSettings = true;
  };
  systemd.services.nginx = {
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
  };

  # Keep the admin sites off other VLANs and the Pi's public IPv6 address.
  networking.firewall.sourceScopedRules.https = {
    interfaces = [ "eth0" ];
    sources = allowedClientCIDRs;
    tcpPorts = [ 443 ];
    comment = "Pi HTTPS client";
  };
  assertions = [
    {
      assertion =
        builtins.attrNames config.homelab.operations.lanHttps.sites
        == lib.sort lib.lessThan config.site.network.raspberryPi.httpsSites;
      message = "site.network.raspberryPi.httpsSites must list the HTTPS sites of this Pi; the desktop dashboard reads it.";
    }
    {
      assertion = !builtins.elem 80 config.networking.firewall.allowedTCPPorts;
      message = "Pi HTTPS must not expose an HTTP listener.";
    }
  ];
}
