{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  https = config.homelab.operations.lanHttps;
  ingressDirectory = "/run/nginx/private-web-ingress";
  compatibilitySocket = "unix:${ingressDirectory}/compatibility.sock";
  strictSocket = "unix:${ingressDirectory}/strict.sock";
  compatibilityHosts = [
    "_homelab-reject-unknown"
    "private-web"
  ]
  ++ map (label: "${label}.${https.domain}") (builtins.attrNames https.sites);
  strictHost = "private-web-strict";
  socketListen = addr: [
    {
      inherit addr;
      port = null;
      ssl = true;
      proxyProtocol = true;
    }
  ];
  frontAddress = addr: if lib.hasInfix ":" addr && !lib.hasPrefix "[" addr then "[${addr}]" else addr;
  frontListeners = lib.concatMapStringsSep "\n" (
    addr: "listen ${frontAddress addr}:443;"
  ) https.listenAddresses;
  privateWebClientCIDRs = [
    "127.0.0.0/8"
    config.site.network.trustedLanCIDR
    config.site.network.wireguardVpnCIDR
  ];
  domainPattern = lib.replaceStrings [ "." ] [ "\\." ] https.domain;
  privateServerName = "~^[a-z0-9][a-z0-9-]*\\.${domainPattern}$";
  routes = "/var/lib/private-web/routes";
  route = myLib.writers.writeShellApplication { inherit pkgs; } {
    name = "private-web-route";
    runtimeInputs = with pkgs; [
      coreutils
      diffutils
      gawk
      systemd
      util-linux
    ];
    text = ''
      usage() {
        printf 'Usage: %s set LABEL SERVICE | remove LABEL\n' "$0" >&2
        exit 2
      }

      valid_label() {
        [[ "$1" =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]]
      }

      action=''${1:-}
      label=''${2:-}
      valid_label "$label" || usage
      case "$action" in
        set)
          [[ $# == 3 ]] || usage
          valid_label "$3" || usage
          ;;
        remove) [[ $# == 2 ]] || usage ;;
        *) usage ;;
      esac

      if (( EUID != 0 )); then
        printf 'Route registration requires root.\n' >&2
        exit 1
      fi
      case "$label" in
        ${lib.concatStringsSep "|" (builtins.attrNames https.sites)})
          printf 'The desktop already declares this HTTPS site.\n' >&2
          exit 1
          ;;
      esac

      cd ${lib.escapeShellArg routes}
      exec 9>.lock
      flock -w 10 9
      file="$label.map"
      pending=$(mktemp -d -- .pending.XXXXXXXX)
      changed=0
      hosts_file=../hosts
      cleanup() {
        if (( changed )); then
          if [[ -f "$pending/previous" ]]; then
            mv -T -- "$pending/previous" "$file"
          else
            rm -f -- "$file"
          fi
          if [[ -f "$pending/previous-hosts" ]]; then
            mv -T -- "$pending/previous-hosts" "$hosts_file"
          fi
          systemctl reload nginx.service || true
        fi
        rm -rf -- "$pending"
      }
      trap cleanup EXIT
      trap 'exit 130' INT
      trap 'exit 143' TERM
      if [[ -f "$file" ]]; then
        cp -p -- "$file" "$pending/previous"
      elif [[ "$action" == remove ]]; then
        exit 0
      fi

      if [[ "$action" == set ]]; then
        printf '%s.%s %s;\n' "$label" ${lib.escapeShellArg https.domain} "$3" > "$pending/route"
        if cmp -s -- "$pending/route" "$file"; then
          route_unchanged=1
        else
          route_unchanged=0
          chgrp nginx "$pending/route"
          chmod 0640 "$pending/route"
          changed=1
          mv -T -- "$pending/route" "$file"
        fi
      else
        route_unchanged=0
        changed=1
        rm -- "$file"
      fi

      shopt -s nullglob
      # Route records use only validated DNS labels. Publish exact local answers
      # so the resolver can retain its upstream rebinding restrictions.
      records=(*.map)
      if (( ''${#records[@]} )); then
        awk -v address=${lib.escapeShellArg config.site.network.desktopTrustedAddress} -- '{ print address, $1 }' "''${records[@]}" > "$pending/hosts"
      else
        : > "$pending/hosts"
      fi
      if ! cmp -s -- "$pending/hosts" "$hosts_file"; then
        cp -p -- "$hosts_file" "$pending/previous-hosts"
        chmod 0644 "$pending/hosts"
        changed=1
        mv -T -- "$pending/hosts" "$hosts_file"
      fi
      if (( ! route_unchanged )); then
        systemctl reload nginx.service
      fi
      changed=0
    '';
  };
in
lib.mkIf https.enable {
  assertions = [
    {
      assertion = lib.all (
        name:
        lib.elem name (compatibilityHosts ++ [ strictHost ])
        && !config.services.nginx.virtualHosts.${name}.quic
      ) (builtins.attrNames config.services.nginx.virtualHosts);
      message = "HTTPS virtual hosts must use the TCP ingress and a private TLS socket.";
    }
  ];

  environment.systemPackages = [ route ];
  systemd.tmpfiles.rules = [
    "d /var/lib/private-web 0755 root root -"
    "d ${routes} 0750 root nginx -"
    "f /var/lib/private-web/hosts 0644 root root -"
  ];

  services.blocky.settings.hostsFile = {
    sources = [ "/var/lib/private-web/hosts" ];
    hostsTTL = "30s";
    loading.refreshPeriod = "30s";
  };
  # The reconciler begins with a bounded read from the DNS provider. If the
  # resolver or API is unavailable, let systemd retry the reconciliation.
  systemd.services.homelab-media-dns = {
    after = [
      "blocky.service"
      "systemd-resolved.service"
    ];
    wants = [
      "blocky.service"
      "systemd-resolved.service"
    ];
  };

  systemd.services.nginx.serviceConfig.ExecStartPre = lib.mkBefore [
    "${pkgs.coreutils}/bin/install -d -m 0700 ${ingressDirectory}"
  ];

  services.nginx = {
    # Routes registered at run time get their own TLS socket. NGINX can apply
    # the default server's TLS settings before it selects a host by SNI, so a
    # strict host cannot share a socket with the other sites.
    streamConfig = lib.mkAfter ''
      map $ssl_preread_server_name $private_web_stream_service {
        default "";
        include ${routes}/*.map;
      }
      map $private_web_stream_service $private_web_backend {
        "" ${compatibilitySocket};
        default ${strictSocket};
      }
      server {
        ${frontListeners}
        ssl_preread on;
        preread_timeout 10s;
        preread_buffer_size 32k;
        proxy_protocol on;
        proxy_connect_timeout 2s;
        proxy_half_close on;
        proxy_timeout 1h;
        proxy_pass $private_web_backend;
      }
    '';

    appendHttpConfig = ''
      set_real_ip_from unix:;
      real_ip_header proxy_protocol;
      map $host $private_web_service {
        default "";
        include ${routes}/*.map;
      }
      # Browsers can reuse HTTP/2 connections across sites on this certificate.
      map $ssl_server_name $private_web_tls_site {
        default "";
        ${lib.concatMapStringsSep "\n" (name: "${name}.${https.domain} 1;") (
          builtins.attrNames https.sites
        )}
        include ${routes}/*.map;
      }
    '';
    virtualHosts =
      lib.genAttrs (lib.remove "private-web" compatibilityHosts) (_: {
        listen = lib.mkForce (socketListen compatibilitySocket);
      })
      // {
        # A client can reuse another site's connection for a registered route.
        # Refuse it here so the route is served only by the strict socket.
        private-web = {
          serverName = privateServerName;
          onlySSL = true;
          useACMEHost = https.certificateHost;
          listen = socketListen compatibilitySocket;
          extraConfig = ''
            access_log off;
            if ($private_web_tls_site = "") { return 421; }
            if ($private_web_service != "") { return 421; }
            return 404;
          '';
        };

        ${strictHost} = {
          serverName = privateServerName;
          default = true;
          onlySSL = true;
          useACMEHost = https.certificateHost;
          listen = socketListen strictSocket;
          extraConfig = ''
            ssl_protocols TLSv1.3;
            ssl_conf_command Groups X25519MLKEM768;
            ssl_session_cache off;
            ssl_session_tickets off;
            ssl_early_data off;
            if ($host != $ssl_server_name) { return 421; }
            ${lib.concatMapStringsSep "\n" (cidr: "allow ${cidr};") privateWebClientCIDRs}
            deny all;
            access_log off;
            client_max_body_size 64k;
            client_body_buffer_size 64k;
            client_body_timeout 10s;
            add_header Strict-Transport-Security "max-age=31536000" always;
            add_header X-Content-Type-Options nosniff always;
            if ($private_web_service = "") { return 404; }
          '';
          locations."/" = {
            proxyPass = "http://unix:/run/$private_web_service/http.sock";
            extraConfig = ''
              proxy_redirect off;
              proxy_connect_timeout 2s;
              proxy_max_temp_file_size 0;
              proxy_set_header Host $host;
              proxy_set_header Forwarded "";
              proxy_set_header Proxy "";
              proxy_set_header X-Real-IP $remote_addr;
              proxy_set_header X-Forwarded-For $remote_addr;
              proxy_set_header X-Forwarded-Proto $scheme;
              proxy_set_header X-Forwarded-Host $host;
              proxy_set_header X-Forwarded-Port $proxy_protocol_server_port;
              proxy_cookie_flags ~.* secure;
            '';
          };
        };
      };
  };
}
