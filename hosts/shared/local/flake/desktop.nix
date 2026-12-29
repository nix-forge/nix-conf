_:
let
  target = (import ../ssh-targets.nix).desktop;
in
{
  perSystem =
    { pkgs, myLib, ... }:
    let
      policy = myLib.ssh.postQuantum;
      sshConfig = policy.clientConfig {
        inherit pkgs target;
        name = "desktop-deployment";
        identityFile = "~/.ssh/id_mldsa87_desktop_deploy";
      };
    in
    {
      # Build and activate the desktop on the desktop itself from another machine.
      packages.desktop-operation = myLib.writers.writeShellApplication { inherit pkgs; } {
        name = "desktop-operation";
        runtimeInputs = [
          (policy.package pkgs)
          pkgs.nh
        ];
        text = ''
          action="''${1:?expected an nh os action}"
          shift
          export NH_SSHOPTS="${policy.nhSshOptions sshConfig}"
          exec nh os "$action" --build-host root@${target.address} \
            --target-host root@${target.address} --builders "" \
            --elevation-strategy none --accept-flake-config --no-write-lock-file .#desktop "$@"
        '';
      };
    };
}
