{ config, pkgs, ... }:
let
  accessoryPorts = {
    start = 51827;
    end = 51828;
  };
in
{
  services.homebridge = {
    enable = true;
    openFirewall = false;
    settings.bridge = {
      name = "Homebridge";
      port = 51826;
      bind = [ "eth0" ];
      advertiser = "avahi";
    };
    settings.ports = accessoryPorts;
    managedUi = {
      enable = true;
      nodePackage = pkgs.nodejs;
      uiUsernameFile = config.nixSeal.secrets.homebridge-ui-username.path;
      uiPasswordFile = config.nixSeal.secrets.homebridge-ui-password.path;
    };
  };

  systemd.services.homebridge.requires = [ "nix-seal.service" ];
  systemd.services.homebridge.after = [ "nix-seal.service" ];

  networking.firewall.sourceScopedRules.homekit = {
    interfaces = [ "eth0" ];
    sources = [ config.site.network.trustedLanCIDR ];
    tcpPorts = [ config.services.homebridge.settings.bridge.port ];
    tcpPortRanges = [
      {
        from = accessoryPorts.start;
        to = accessoryPorts.end;
      }
    ];
    comment = "Pi Homebridge HomeKit";
  };
}
