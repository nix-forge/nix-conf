{ config, ... }: {
  programs.t3code = {
    server.listenPort = config.site.network.t3code.serverPort;
    userSettings.linkedEnvironmentsEnabled = true;
  };
}
