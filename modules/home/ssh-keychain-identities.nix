# Load passphrase-protected SSH keys into the session agent at graphical login.
# macOS reads passphrases from Keychain; Linux asks the Secret Service and feeds
# GCR's SSH agent, which the system must provide.
{
  config,
  lib,
  osConfig ? null,
  pkgs,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
  identities = config.programs.ssh.keychainIdentities;

  keyringLoader =
    name: identity:
    let
      askpass = pkgs.writeShellScript "${identity.secretAttributes.credential or name}-keyring-askpass" ''
        exec ${
          lib.concatStringsSep " " (
            [
              (lib.getExe' pkgs.libsecret "secret-tool")
              "lookup"
            ]
            ++ lib.concatLists (
              lib.mapAttrsToList (attribute: value: [
                (lib.escapeShellArg attribute)
                (lib.escapeShellArg value)
              ]) identity.secretAttributes
            )
          )
        }
      '';
    in
    {
      Unit = {
        Description = "Load the ${identity.label} from the login keyring";
        After = [ "gcr-ssh-agent.socket" ];
        Wants = [ "gcr-ssh-agent.socket" ];
        PartOf = [ "graphical-session.target" ];
        ConditionPathExists = identity.path;
        StartLimitBurst = 3;
        StartLimitIntervalSec = "1min";
      };
      Service = {
        Type = "oneshot";
        Environment = [
          "SSH_AUTH_SOCK=%t/gcr/ssh"
          "SSH_ASKPASS=${askpass}"
          "SSH_ASKPASS_REQUIRE=force"
        ];
        ExecStart = "${lib.getExe' pkgs.openssh "ssh-add"} ${lib.escapeShellArg identity.path}";
        TimeoutStartSec = "15s";
        # The listening socket can accept requests while GCR is still launching
        # its backing ssh-agent process. Retry that brief startup window.
        Restart = "on-failure";
        RestartSec = "2s";
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

  keychainAgent = _: identity: {
    enable = true;
    config = {
      ProgramArguments = [
        "/usr/bin/ssh-add"
        "--apple-use-keychain"
        identity.path
      ];
      EnvironmentVariables = {
        SSH_ASKPASS = "/usr/bin/false";
        SSH_ASKPASS_REQUIRE = "force";
      };
      LimitLoadToSessionType = [ "Aqua" ];
      RunAtLoad = true;
      # Loading fails while the login keychain is locked, such as after an
      # activation over SSH. Try again until it opens.
      KeepAlive.SuccessfulExit = false;
      ThrottleInterval = 60;
    };
  };
in
{
  options.programs.ssh.keychainIdentities = lib.mkOption {
    default = { };
    description = ''
      Keys loaded into the SSH agent at graphical login, keyed by the name of
      the systemd user service or launchd agent that loads them. Linux requires
      GCR's SSH agent (NixOS: services.gnome.gcr-ssh-agent.enable).
    '';
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, ... }: {
          options = {
            path = lib.mkOption {
              type = lib.types.str;
              description = "Absolute path of the private key.";
            };
            label = lib.mkOption {
              type = lib.types.str;
              default = name;
              description = "Human-readable key name used in service descriptions.";
            };
            secretAttributes = lib.mkOption {
              type = lib.types.attrsOf lib.types.str;
              default = {
                application = "ssh-keychain-identity";
                credential = name;
              };
              description = ''
                Linux: Secret Service attributes identifying the stored
                passphrase, as given to `secret-tool store`.
              '';
            };
          };
        }
      )
    );
  };

  config = {
    # A standalone home cannot see whether its system runs the agent.
    assertions = [
      {
        assertion =
          !isLinux
          || identities == { }
          || osConfig == null
          || (osConfig.services.gnome.gcr-ssh-agent.enable or false);
        message = "programs.ssh.keychainIdentities feeds GCR's SSH agent; enable services.gnome.gcr-ssh-agent.";
      }
    ];
    systemd.user.services = lib.mkIf isLinux (lib.mapAttrs keyringLoader identities);
    launchd.agents = lib.mkIf isDarwin (lib.mapAttrs keychainAgent identities);
  };
}
