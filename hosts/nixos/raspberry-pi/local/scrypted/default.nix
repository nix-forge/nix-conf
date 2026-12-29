{ config, inputs, ... }:
let
  personal = inputs.nixpkgs-personal;
in
{
  services.scrypted = {
    enable = true;
    package = personal.packages.aarch64-linux.scrypted-server;
    nodePackage = personal.legacyPackages.aarch64-linux.nodejs_24;
    listenAddress = config.site.network.raspberryPi.serverAddress;
    uiUsernameFile = config.nixSeal.secrets.scrypted-ui-username.path;
    uiPasswordFile = config.nixSeal.secrets.scrypted-ui-password.path;
  };

  systemd.services.scrypted = {
    after = [ "nix-seal.service" ];
    requires = [ "nix-seal.service" ];
    serviceConfig = {
      MemoryHigh = "1024M";
      MemoryMax = "1280M";
    };
  };
}
