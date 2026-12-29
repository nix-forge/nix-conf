{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  retirePreview = pkgs.writeText "retire-dnssec-preview.sh" (
    myLib.writers.checkedShellText { inherit pkgs; } {
      name = "retire-dnssec-preview";
      text = ''
        # shellcheck shell=bash
        if [[ -L $1 && $(readlink -- "$1") == "$2" ]]; then
          rm -- "$1"
          rm -f -- "$2"
        fi
      '';
    }
  );
  checkedShellText = myLib.writers.checkedShellText { inherit pkgs; };
  lanHttps = config.homelab.operations.lanHttps;
in
{
  networking.dnsBlocker = {
    bootstrapUpstreams = [
      "https://1.1.1.1/dns-query"
      "https://9.9.9.9/dns-query"
    ];
    enable = true;

    # These independently operated DoH resolvers are a desktop-local privacy,
    # availability, and jurisdiction choice. Blocky uses one per query and
    # fails over when necessary rather than racing every query to both.
    upstreams = [
      "https://dns.quad9.net/dns-query"
      "https://cloudflare-dns.com/dns-query"
    ];

    # Add a domain here only after confirming it is a false positive. The
    # short block TTL makes a correction take effect promptly.
    allowlist = [ ];
    # ACME publishes a new TXT record after its first lookup.
    negativeCacheTime = "30s";
    # Namespace DNS is carried inside WireGuard and has its own firewall.
    blockPlaintextEgress = true;
    # Permit private answers for the desktop's declared sites.
    rebindingAllowlist = lib.optionals lanHttps.enable (
      lib.mapAttrsToList (name: _: "${name}.${lanHttps.domain}") lanHttps.sites
    );
  };

  # Retire only the owned scoped DNS repair when the declarative unit takes over.
  system.activationScripts.desktopDnssecPreviewCleanup.text = checkedShellText {
    name = "retire-dnssec-preview";
    text = ''
      source ${retirePreview} \
        /etc/systemd/system.control/blocky.service.d/90-desktop-dnssec-preview.conf \
        /nix/var/nix/gcroots/desktop-dnssec-preview
    '';
  };
}
