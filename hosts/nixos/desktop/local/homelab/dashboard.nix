{ config, lib, ... }:
let
  localHttps = config.homelab.operations.lanHttps;
  piHosts = lib.genAttrs config.site.network.raspberryPi.httpsSites (
    name: "${name}.${config.site.network.homelabDomain}"
  );
  piCatalog = lib.mapAttrs (_: host: {
    url = "https://${host}";
    group = "Raspberry Pi";
    description = "Raspberry Pi";
  }) piHosts;
  # Known applications bring their own title, icon and group. Only sites that
  # nix-homelab does not know, or that this host names differently, appear here.
  presentation = {
    navidrome = {
      title = "Navidrome";
      group = "Media";
      icon = "navidrome";
      description = "Music library";
    };
    aurral = {
      title = "Aurral";
      group = "Media";
    };
    news = {
      title = "News";
      group = "Reading";
      description = "News reader";
    };
    bookorbit = {
      title = "BookOrbit";
      group = "Reading";
      description = "Find and request books";
    };
    slskd.title = "Slskd";
    actual = {
      title = "Actual Budget";
      group = "Tools";
      icon = "actual-budget";
    };
    pdf = {
      title = "Stirling PDF";
      group = "Tools";
      icon = "stirling-pdf";
    };
    wardrobe = {
      title = "Wardrobe";
      group = "Tools";
    };
    homebridge = {
      title = "Homebridge";
      icon = "homebridge";
      description = "HomeKit bridge";
    };
    scrypted = {
      title = "Scrypted";
      icon = "scrypted";
      description = "Camera and device bridge";
    };
    identity = {
      title = "Identity";
      icon = "keycloak";
    };
  };
  published = lib.filterAttrs (
    name: _: builtins.hasAttr name localHttps.sites || builtins.hasAttr name piHosts
  ) presentation;
in
{
  networking.dnsBlocker.rebindingAllowlist = lib.mkAfter (
    lib.optionals localHttps.enable (builtins.attrValues piHosts)
  );

  nixSeal.secrets.homelab-dashboard-env = {
    restartUnits = [ "homepage-dashboard.service" ];
  };

  homelab.operations.dashboard = {
    enable = true;
    exposeViaLanHttps = true;
    authEnvironmentFile = config.nixSeal.secrets.homelab-dashboard-env.path;
    groupOrder = [
      "Media"
      "Reading"
      "Automation"
      "Tools"
      "Services"
      "Raspberry Pi"
    ];
    groupColumns."Raspberry Pi" = 2;
    catalog = lib.recursiveUpdate piCatalog published;
  };
}
