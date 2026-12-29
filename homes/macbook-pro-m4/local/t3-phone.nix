{ config, ... }:
let
  inherit (config.site.network) t3code;
in
{
  # A stable home HTTPS endpoint without a listener on untrusted Wi-Fi.
  # The desktop alias uses its reserved LAN address, reachable both at home
  # and through the home WireGuard VPN. The shared service owns reconnection.
  services.sshForwards.t3code-phone-tunnel = {
    host = "desktop";
    direction = "remote";
    bindPort = t3code.macbookForwardPort;
    targetPort = t3code.serverPort;
    connectTimeoutSeconds = 10;
    serverAliveInterval = 15;
  };
}
