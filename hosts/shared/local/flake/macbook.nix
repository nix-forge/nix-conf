{ lib, ... }:
let
  targets = import ../ssh-targets.nix;
  configuration = "macbook-pro-m4";
in
{
  perSystem =
    { pkgs, myLib, ... }:
    let
      policy = myLib.ssh.postQuantum;
      connect = import ../macbook-ssh-proxy.nix { inherit pkgs myLib; };
      sshConfig =
        name: target: identityFile:
        policy.clientConfig {
          inherit
            pkgs
            name
            target
            identityFile
            ;
          fdProxy = if pkgs.stdenv.hostPlatform.isLinux then connect else null;
        };
      transfer = sshConfig "macbook-deployment" targets.macbook "~/.ssh/id_mldsa87_macbook_deploy";
      # macOS lets a session change apps only if its SSH server has that
      # permission. The ML-DSA server's store path changes with every update, so
      # the permission can only stay with Apple's server.
      activation =
        sshConfig "macbook-activation" targets.macbookSystem
          "~/.ssh/id_ed25519_macbook_deploy";
      name = "${configuration}-operation";
    in
    {
      # Build and activate the MacBook from a verified export of this checkout.
      packages.${name} = myLib.writers.writeShellApplication { inherit pkgs; } {
        inherit name;
        runtimeInputs = [ (policy.package pkgs) ];
        text = ''
          case "''${1:?expected build or switch}" in
          build) kind=build ;;
          switch) kind=deploy ;;
          *)
            echo "expected build or switch, got: $1" >&2
            exit 2
            ;;
          esac
          shift
          export NIX_CONF_MAC_SSH_CONFIG=${transfer}
          export NIX_CONF_MAC_ACTIVATION_SSH_CONFIG=${activation}
          exec ${lib.getExe pkgs.workstation-runtime.macSource} auto \
            --host ${targets.macbook.hostKeyAlias} --kind "$kind" \
            --configuration ${configuration} -- "$@"
        '';
      };
    };
}
