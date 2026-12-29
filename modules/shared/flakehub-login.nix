# Log Determinate Nixd in to FlakeHub with a token delivered at runtime, for
# instance by a secret manager. Nixd owns the netrc it generates.
let
  interface = { lib, ... }: {
    options.services.flakehubLogin.tokenFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/run/secrets/flakehub-token";
      description = "Runtime file holding the FlakeHub token. Null disables the login.";
    };
  };
in
{
  nixos =
    {
      config,
      inputs,
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      cfg = config.services.flakehubLogin;
    in
    {
      imports = [ interface ];
      options.services.flakehubLogin.credentialUnits = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "nix-seal.service" ];
        description = "Units which provide the token file and must finish first.";
      };

      config = lib.mkIf (cfg.tokenFile != null) {
        systemd.services.flakehub-login = {
          description = "Authenticate Determinate Nix with the sealed FlakeHub token";
          wantedBy = [ "multi-user.target" ];
          wants = [ "network-online.target" ];
          requires = cfg.credentialUnits ++ [ "nix-daemon.service" ];
          # Login may need the network even when network-online.target has no
          # wait provider. Do not delay boot while authenticating.
          after = [
            "multi-user.target"
            "network-online.target"
          ]
          ++ cfg.credentialUnits
          ++ [ "nix-daemon.service" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            UMask = "0077";
            TimeoutStartSec = 60;
            Restart = "on-failure";
            RestartSec = "1min";
            ExecStart = utils.escapeSystemdExecArgs [
              "${inputs.determinate.packages.${pkgs.stdenv.hostPlatform.system}.default}/bin/determinate-nixd"
              "auth"
              "login"
              "token"
              "--token-file"
              cfg.tokenFile
            ];
          };
        };
      };
    };

  darwin =
    {
      config,
      lib,
      myLib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.flakehubLogin;
    in
    {
      imports = [ interface ];

      # Secret activation must have materialized the token before this runs.
      config = lib.mkIf (cfg.tokenFile != null) {
        system.activationScripts.postActivation.text = lib.mkOrder 2000 (
          myLib.writers.renderBashText { inherit pkgs; } {
            name = "authenticate-flakehub.sh";
            text = ''
              # shellcheck shell=bash
              /usr/local/bin/determinate-nixd auth login token \
                --token-file @tokenFile@
            '';
          } { tokenFile = lib.escapeShellArg cfg.tokenFile; }
        );
      };
    };
}
