{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  writeBashTemplate = myLib.writers.writeBashTemplate { inherit pkgs; };
  writeShellScript = myLib.writers.writeShellScript { inherit pkgs; };
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
  systemdUtils = import (pkgs.path + "/nixos/lib/utils.nix") {
    inherit lib pkgs;
    config = { };
  };

  cfg = config.services.actual;
  stateDir = "${config.xdg.stateHome}/actual";
  serverFiles = "${cfg.dataDir}/server-files";
  userFiles = "${cfg.dataDir}/user-files";
  localUrl = "http://${cfg.hostname}:${toString cfg.port}";

  loopbackHosts = [
    "127.0.0.1"
    "localhost"
    "::1"
  ];

  actualConfig = cfg.extraSettings // {
    inherit (cfg) hostname port;
    inherit (cfg) dataDir;
    inherit serverFiles userFiles;
    loginMethod = "password";
    allowedLoginMethods = [ "password" ];
    trustedProxies = [
      "127.0.0.1/32"
      "::1/128"
    ];
    trustedAuthProxies = [ ];
  };

  generatedConfig = (pkgs.formats.json { }).generate "actual-config.json" actualConfig;
  serverCommand = [
    (lib.getExe' cfg.package "actual-server")
    "--config"
    generatedConfig
  ];
  privateDirectories = lib.escapeShellArgs [
    stateDir
    cfg.dataDir
    serverFiles
    userFiles
  ];

  actualOpen = writeBashTemplate {
    name = "actual-open";
    text = ''
      #!@bash@
      # shellcheck shell=bash
      set -euo pipefail

      exec @openCommand@ @url@
    '';
    dir = "bin";
    replacements = {
      bash = lib.getExe pkgs.bash;
      openCommand = if isDarwin then "/usr/bin/open" else lib.getExe' pkgs.xdg-utils "xdg-open";
      url = lib.escapeShellArg localUrl;
    };
  };

  prepareDirectories = writeShellScript "actual-prepare-directories" ''
    set -eu
    umask 0077
    ${lib.getExe' pkgs.coreutils "mkdir"} -p -- ${privateDirectories}
    ${lib.getExe' pkgs.coreutils "chmod"} 700 -- ${privateDirectories}
  '';

  # launchd opens its log paths before starting the program. Open the logs
  # after the launcher has prepared their parent.
  launchActual = writeShellScript "actual-launch" ''
    set -eu
    umask 0077
    ${prepareDirectories}
    exec ${lib.escapeShellArgs serverCommand} \
      >>${lib.escapeShellArg "${stateDir}/launchd.out.log"} \
      2>>${lib.escapeShellArg "${stateDir}/launchd.err.log"}
  '';
in
{
  options.services.actual = {
    enable = lib.mkEnableOption "Actual Budget local server";

    package = lib.mkPackageOption pkgs "actual-server" { };

    port = lib.mkOption {
      type = lib.types.port;
      default = 5006;
      description = "Local host port for the Actual Budget web UI and sync server.";
    };

    hostname = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Address Actual listens on. Keep this loopback-only unless a secure proxy or private tunnel is configured.";
    };

    allowNonLoopback = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Allow Actual to bind to a non-loopback address.";
    };

    dataDir = lib.mkOption {
      type = lib.types.path;
      default = "${
        if config.xdg.userDirs.documents != null then
          config.xdg.userDirs.documents
        else
          "${config.home.homeDirectory}/Documents"
      }/Actual";
      defaultText = lib.literalExpression ''"<Documents directory or homeDirectory/Documents>/Actual"'';
      description = "Directory for Actual server state, account metadata, and budget sync files.";
    };

    openOnActivation = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Open the local Actual URL after Home Manager activation.";
    };

    extraSettings = lib.mkOption {
      inherit ((pkgs.formats.json { })) type;
      default = { };
      description = ''
        Extra Actual server config.json settings. Do not put bank credentials or
        SimpleFIN setup tokens here; enter the one-time SimpleFIN setup token in
        the Actual UI. Actual end-to-end encryption protects budget data, but
        bank sync tokens are stored server-side and are not covered by it.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = isDarwin || isLinux;
        message = "services.actual supports Linux and Darwin Home Manager hosts.";
      }
      {
        assertion = cfg.allowNonLoopback || builtins.elem cfg.hostname loopbackHosts;
        message = "services.actual.hostname must stay loopback-only unless services.actual.allowNonLoopback is enabled.";
      }
    ];

    home = {
      packages = [
        cfg.package
        actualOpen
      ];

      activation.actualOpen = lib.mkIf cfg.openOnActivation (
        lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          run ${actualOpen}/bin/actual-open >/dev/null 2>&1 || true
        ''
      );

    };

    systemd.user.services.actual = lib.mkIf isLinux {
      Unit.Description = "Actual Budget local server";
      Service = {
        ExecStartPre = toString prepareDirectories;
        ExecStart = systemdUtils.escapeSystemdExecArgs serverCommand;
        Environment = [ "NODE_ENV=production" ];
        Restart = "on-failure";
        RestartSec = 5;
        UMask = "0077";
      };
      Install.WantedBy = [ "default.target" ];
    };

    launchd.agents.actual = lib.mkIf isDarwin {
      enable = true;
      domain = lib.mkDefault "user";
      config = {
        Label = "dev.user.actual";
        ProgramArguments = [ (toString launchActual) ];
        RunAtLoad = true;
        KeepAlive = true;
        ProcessType = "Background";
        EnvironmentVariables = {
          NODE_ENV = "production";
        };
      };
    };
  };
}
