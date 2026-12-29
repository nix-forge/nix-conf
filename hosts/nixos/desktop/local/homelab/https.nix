# Publicly trusted certificate for private media applications. DNS-01 needs no
# router forwarding. The host firewall admits the trusted LAN and UniFi
# WireGuard networks, and nginx applies the access policy for each site.
{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  checkedShellText = myLib.writers.checkedShellText { inherit pkgs; };
  domain = config.site.network.homelabDomain;
  inherit (config.site.network) t3code;
  siteNames = builtins.attrNames config.homelab.operations.lanHttps.sites;
  lanAddress = config.site.network.desktopTrustedAddress;
  # The static homelab sites keep their per-peer WireGuard access policy.
  httpsClientCIDRs = [
    config.site.network.trustedLanCIDR
  ]
  ++ config.site.network.personalVpnClientCIDRs;
  ingressCIDRs = "${config.site.network.trustedLanCIDR}, ${config.site.network.wireguardVpnCIDR}";
  mediaDnsUnit = "homelab-media-dns.service";
  lanReadyUnit = "homelab-lan-ready.service";
  lanWatchUnit = "homelab-lan-watch.service";
  uplinks = import ../hardware/.uplinks.nix;
  waitForLan = "${config.systemd.package}/lib/systemd/systemd-networkd-wait-online --interface=${uplinks.wired}:routable --ipv4";
in
{
  imports = [ ../../../../shared/local/homelab-acme.nix ];

  nixSeal.secrets.homelab-cloudflare-dns-token = { };
  nixSeal.secrets.homelab-cloudflare-zone-id = { };

  security.acme = {
    acceptTerms = true;
    certs.${domain} = {
      # Keep recursive propagation checks on the local Blocky -> DoH path.
      dnsResolver = "127.0.0.1:5335";
      credentialFiles.CF_DNS_API_TOKEN_FILE = config.nixSeal.secrets.homelab-cloudflare-dns-token.path;
    };
  };

  # Run renewal after the desktop's recursive resolver and DNS reconciliation.
  systemd.services."acme-order-renew-${domain}" = {
    after = [
      "blocky.service"
      mediaDnsUnit
    ];
    requires = [
      "blocky.service"
      mediaDnsUnit
    ];
  };

  # The monitor listens for networkd events in an active service so a missing
  # cable cannot hold up multi-user.target. Launch the wired listeners once
  # networkd reports a routable IPv4 address.
  systemd.services.homelab-lan-watch = {
    description = "Start homelab HTTPS when Ethernet is ready";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-networkd.service" ];
    requires = [ "systemd-networkd.service" ];
    onSuccess = [
      "caddy.service"
      "nginx.service"
      mediaDnsUnit
    ];
    serviceConfig = {
      Type = "exec";
      ExecStart = "${waitForLan} --timeout=0";
      Restart = "on-failure";
      RestartSec = "30s";
    };
  };

  # Check readiness afresh for manual starts and scheduled jobs. If Ethernet
  # has dropped since boot, the monitor will start ingress when it returns.
  systemd.services.homelab-lan-ready = {
    description = "Wait for the homelab Ethernet IPv4 address";
    after = [ "systemd-networkd.service" ];
    requires = [ "systemd-networkd.service" ];
    onFailure = [ lanWatchUnit ];
    serviceConfig = {
      Type = "oneshot";
      TimeoutStartSec = "35s";
      ExecStart = "${waitForLan} --timeout=30";
    };
  };

  systemd.services.caddy = {
    wantedBy = lib.mkForce [ ];
    after = [ lanReadyUnit ];
    requires = [ lanReadyUnit ];
  };

  systemd.services.nginx = {
    wantedBy = lib.mkForce [ ];
    after = [ lanReadyUnit ];
    requires = [ lanReadyUnit ];
  };

  systemd.services.homelab-media-dns = {
    description = "Reconcile the private-address wildcard DNS record for HTTPS sites";
    # ACME requires this unit and starts it before ordering. A success trigger
    # here would start ACME again after every renewal preflight.
    # DNS-01 and the record API can use either uplink. The declared address is
    # stable, so the certificate path does not have to wait for the wired link.
    unitConfig = {
      StartLimitIntervalSec = 600;
      StartLimitBurst = 3;
    };
    serviceConfig = {
      Type = "oneshot";
      Restart = "on-failure";
      RestartSec = "15s";
      RestartSteps = 2;
      RestartMaxDelaySec = "1min";
      TimeoutStartSec = "120s";
      ExecStart = "${lib.getExe' pkgs.workstation-runtime.homelabServiceProtocols "ensure-homelab-dns"} ${lib.escapeShellArg domain} ${lib.escapeShellArg lanAddress} ${lib.escapeShellArgs siteNames}";
      LoadCredential = [
        "cloudflare-token:${config.nixSeal.secrets.homelab-cloudflare-dns-token.path}"
        "cloudflare-zone-id:${config.nixSeal.secrets.homelab-cloudflare-zone-id.path}"
      ];
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
    };
  };

  homelab.operations.lanHttps = {
    enable = true;
    inherit domain;
    certificateHost = domain;
    listenAddresses = [
      "127.0.0.1"
      lanAddress
    ];
    allowedCIDRs = [ "127.0.0.0/8" ] ++ httpsClientCIDRs;
    # Known applications bring their own address and proxy settings.
    sites =
      lib.genAttrs [
        "bazarr"
        "jellyfin"
        "lidarr"
        "miniflux"
        "prowlarr"
        "qbittorrent"
        "radarr"
        "seerr"
        "slskd"
        "sonarr"
      ] (_: { })
      // {
        t3-desktop = {
          upstream = "http://127.0.0.1:${toString t3code.serverPort}";
          streaming = true;
        };
        t3-macbook = {
          # The MacBook owns an outbound SSH tunnel, including when on its VPN.
          upstream = "http://127.0.0.1:${toString t3code.macbookForwardPort}";
          streaming = true;
        };
        navidrome.upstream = "http://127.0.0.1:${toString config.services.navidrome.settings.Port}";
        news.upstream = "http://${config.services.miniflux.config.LISTEN_ADDR}";
        aurral.upstream = config.homelab.desktopAurral.backendUrl;
        actual = {
          upstream = "http://127.0.0.1:${toString config.services.actual.settings.port}";
          # Actual enforces OIDC login and manual account creation. Use the same
          # approved LAN and VPN policy as the other authenticated sites.
        };
      }
      // lib.optionalAttrs config.services.keycloak.enable {
        identity = {
          upstream = "http://127.0.0.1:${toString config.services.keycloak.settings.http-port}";
          # Browser OIDC redirects must work for every approved Actual client.
          allowedCIDRs = [
            "127.0.0.0/8"
          ]
          ++ lib.optionals (
            config.services.actual.enable || config.services.wardrowbe.enable
          ) httpsClientCIDRs;
        };
      }
      // lib.optionalAttrs config.services.wardrowbe.enable {
        wardrobe.upstream = "http://127.0.0.1:${toString config.services.wardrowbe.frontendPort}";
      };
  };

  # Retire the scoped phone-access rollout when the generated units take over.
  system.activationScripts.t3PhonePreviewCleanup.text = checkedShellText {
    name = "retire-phone-preview";
    text = ''
      for service in nginx blocky; do
        override="/etc/systemd/system.control/$service.service.d/90-t3-phone-preview.conf"
        root="/nix/var/nix/gcroots/t3-phone-$service-unit"
        if [ -L "$override" ] && [ "$(readlink "$override")" = "$root" ]; then
          rm -- "$override"
          rm -f -- "$root" "/nix/var/nix/gcroots/t3-phone-$service-config"
        fi
      done
    '';
  };

  system.activationScripts.privateWebIngressCleanup.text = checkedShellText {
    name = "retire-private-web-ingress-rollout";
    text = ''
      for service in nginx nftables; do
        override="/etc/systemd/system.control/$service.service.d/90-private-web-ingress.conf"
        if [ -L "$override" ] && [ "$(readlink "$override")" = "/var/lib/private-web/ingress/$service.conf" ]; then
          rm -- "$override"
        fi
      done
    '';
  };

  # Actual can transfer financial data in both directions. Do not let nginx
  # spill large imports or responses into temporary files on the plain root.
  services.nginx.virtualHosts."actual.${domain}".locations."/".extraConfig = lib.mkAfter ''
    proxy_request_buffering off;
    proxy_buffering off;
    proxy_ignore_headers X-Accel-Buffering;
    proxy_max_temp_file_size 0;
    client_max_body_size 100m;
  '';

  # The private proxy serves HTTPS only. Keep cleartext HTTP closed.
  networking.firewall.extraInputRules = lib.mkAfter ''
    iifname { ${uplinks.nftNames} } ip saddr { ${ingressCIDRs} } ip daddr ${lanAddress} tcp dport 443 accept comment "private HTTPS from trusted LAN and WireGuard"
  '';

  assertions = [
    {
      assertion =
        config.services.nginx.enable
        && config.networking.firewall.enable
        && config.networking.nftables.enable
        && !config.services.jellyfin.openFirewall
        && !builtins.elem 8096 config.networking.firewall.allowedTCPPorts
        && !builtins.elem 443 config.networking.firewall.allowedTCPPorts
        && !builtins.elem 80 config.networking.firewall.allowedTCPPorts;
      message = "Media HTTPS must use source-scoped firewall rules, and direct Jellyfin HTTP must remain closed.";
    }
  ];
}
