{ config, lib, ... }:
let
  cfg = config.homelab.desktopAurral;
  inherit (config.homelab.vpn.namespace) bindAddress;
  lidarrPort = config.services.lidarr.settings.server.port;
in
{
  options.homelab.desktopAurral.httpPort = lib.mkOption {
    type = lib.types.ints.between 1024 65535;
    default = 3001;
    description = "Unprivileged HTTP port Aurral listens on inside the VPN namespace.";
  };
  options.homelab.desktopAurral.backendUrl = lib.mkOption {
    type = lib.types.str;
    readOnly = true;
    internal = true;
    default = "http://${bindAddress}:${toString config.homelab.desktopAurral.httpPort}";
    description = "URL used by host services to reach Aurral over the VPN namespace's host link.";
  };

  config = {
    homelab.vpn = {
      # Host clients reach Aurral on the namespace side of the host link; the
      # namespace still has no route into the host network.
      namespace.hostIngressPorts.tcp = [ cfg.httpPort ];
      # When Lidarr stays on the host, Wyrmhole proxies its loopback port
      # into the namespace. Every confined service can use it, so Lidarr must
      # keep authentication on. A confined Lidarr shares Aurral's namespace.
      hostServices = lib.mkIf (!config.homelab.apps.lidarr.vpn.enable) { lidarr.port = lidarrPort; };
    };

    assertions = [
      {
        assertion = cfg.httpPort != lidarrPort;
        message = "Aurral and Lidarr need distinct ports: Lidarr's is proxied into Aurral's namespace.";
      }
    ];
  };
}
