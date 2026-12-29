{
  config,
  lib,
  myLib,
  pkgs,
  osConfig,
  ...
}:
let
  writeShellApplication = myLib.writers.writeShellApplication { inherit pkgs; };
  state = "${config.xdg.stateHome}/google-drive";
  mount = "${config.home.homeDirectory}/Google Drive";
  password = config.nixSeal.secrets.google-drive-config-password.path;
  client = config.nixSeal.secrets.google-drive-oauth-client.path;
  policy = pkgs.writeText "google-drive-policy.json" (
    builtins.toJSON {
      stateDirectory = state;
      mountDirectory = mount;
      passwordFile = password;
      clientFile = client;
      runtimeDirectory = "/run/user/${toString osConfig.users.users.${config.home.username}.uid}";
      rclone = lib.getExe pkgs.rclone;
      cat = lib.getExe' pkgs.coreutils "cat";
      systemctl = lib.getExe' pkgs.systemd "systemctl";
      notify = lib.getExe' pkgs.libnotify "notify-send";
    }
  );
  helper = pkgs.workstation-runtime.googleDriveRuntime;
  command = writeShellApplication {
    name = "google-drive";
    text = ''
      exec ${lib.getExe helper} --policy ${policy} "$@"
    '';
  };
in
{
  assertions = [
    {
      assertion = osConfig.hardware.storage.encryptedRoot.enable;
      message = "Google Drive's plaintext VFS cache and swapped OAuth setup files require the desktop's encrypted storage.";
    }
  ];

  nixSeal.secrets = {
    google-drive-config-password.generate = true;
    # Only the first setup reads it.
    google-drive-oauth-client = {
      optional = true;
      description = "Google Cloud, OAuth clients, Desktop app, client JSON";
    };
  };

  home.packages = [
    pkgs.rclone
    command
  ];
  xdg.desktopEntries.google-drive-web = {
    name = "Google Drive on the web";
    comment = "Edit Google Docs, Sheets and Slides in the browser";
    exec = "${lib.getExe' pkgs.xdg-utils "xdg-open"} https://drive.google.com/";
    icon = "google-drive";
    categories = [
      "Network"
      "Office"
    ];
    terminal = false;
  };
  home.activation.googleDriveDirectories = lib.hm.dag.entryBefore [ "syncDirectoryBookmarks" ] ''
    run ${lib.getExe command} init
  '';
  xdg.directoryBookmarks.enable = true;
  xdg.directoryBookmarks.entries = [
    {
      path = mount;
      label = "Google Drive";
    }
  ];

  systemd.user.services.google-drive = {
    Unit = {
      Description = "Google Drive cached filesystem";
      Documentation = [ "https://rclone.org/drive/" ];
      After = [ "graphical-session-pre.target" ];
      PartOf = [ "graphical-session.target" ];
      ConditionPathExists = [
        "${state}/rclone.conf"
        password
      ];
      StartLimitIntervalSec = 300;
      StartLimitBurst = 5;
    };
    Service = {
      Type = "notify";
      NotifyAccess = "all";
      ExecStart = "${lib.getExe command} mount";
      ExecStopPost = "${lib.getExe command} stopped";
      Restart = "on-failure";
      RestartSec = 30;
      TimeoutStartSec = 120;
      TimeoutStopSec = 120;
      KillSignal = "SIGTERM";
      KillMode = "mixed";
      UMask = "0077";
      LimitCORE = 0;
      # The FUSE helper needs its setuid wrapper; NoNewPrivileges and private
      # mount namespaces would prevent mounting in the desktop user's session.
      Environment = [ "PATH=/run/wrappers/bin:${lib.makeBinPath [ pkgs.fuse3 ]}" ];
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
