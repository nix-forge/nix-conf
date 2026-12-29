_: {
  programs.vscode = {
    rust.denyWarnings = true;

    remote.clientSettings = {
      "remote.SSH.serverInstallPath" = {
        "perlmutter.nersc.gov" = "/pscratch/sd/i/imh39";
        "perlmutter-agent" = "/pscratch/sd/i/imh39";
      };
      "remote.SSH.remotePlatform".desktop = "linux";
      "remote.SSH.maxReconnectionAttempts" = 2;
      # Allow brief network interruptions without keeping disconnected Linux
      # extension hosts and language servers around for the default three hours.
      "remote.SSH.reconnectionGraceTime" = 1800;
      "remote.SSH.useFlock" = false;
    };
  };
}
