{ config, ... }:
let
  domain = config.site.network.homelabDomain;
in
{
  security.acme.certs.${domain} = {
    dnsProvider = "cloudflare";
    extraDomainNames = [ "*.${domain}" ];

    # The local resolver checks public propagation without direct DNS egress
    # from Lego. The certificate authority validates independently.
    dnsAuthoritativePropagationCheck = false;
    dnsRecursivePropagationCheck = true;
    group = "nginx";
  };

  # Allow for the recursive resolver's cached responses to expire.
  systemd.services."acme-order-renew-${domain}".environment.CLOUDFLARE_PROPAGATION_TIMEOUT = "600";
}
