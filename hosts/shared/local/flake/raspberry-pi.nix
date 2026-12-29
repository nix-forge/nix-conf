{
  inputs,
  config,
  lib,
  ...
}:
let
  inherit (config.flake) nixosConfigurations;
  inherit (config.nixConfigFramework.hosts) nixos;
  host = nixos.raspberry-pi;
  target = (import ../ssh-targets.nix).raspberryPi;
  keys = import ../keys;
  inherit (import ../network-topology.nix) sshKeyExchange;
  buildHost = (import ../build-policy.nix).raspberry-pi.host;
  buildPlatform = nixos.${buildHost}.system;
  configuration = "raspberry-pi-emulated";
  vendorCache = (import ../../../../modules/shared/.cache-providers.nix).raspberry-pi;
  requireDesktop = ''
    if [[ "$(hostname -s)" != ${lib.escapeShellArg buildHost} ]]; then
      echo "Build the Raspberry Pi system on ${buildHost}." >&2
      exit 1
    fi
  '';
  configureArmBuilder = ''
    export NIX_REMOTE=daemon
    export NIX_CONFIG="''${NIX_CONFIG:-}
    store = daemon
    builders =
    extra-extra-platforms = ${host.system}
    extra-substituters = ${vendorCache.url}
    extra-trusted-public-keys = ${vendorCache.key}"
  '';
  installer = inputs.nixos-raspberrypi.nixosConfigurations.rpi4-installer.extendModules {
    modules = [
      ({ lib, ... }: {
        networking.hostName = "raspberry-pi-installer";
        users.users.root.openssh.authorizedKeys.keys = [
          (builtins.readFile keys.desktop.raspberryPiAdmin)
          (builtins.readFile keys.macbook.raspberryPiAdmin)
        ];
        services.openssh = {
          hostKeys = [
            {
              type = "ed25519";
              path = "/etc/ssh/ssh_host_ed25519_key";
            }
          ];
          settings = {
            PasswordAuthentication = lib.mkForce false;
            KbdInteractiveAuthentication = lib.mkForce false;
            PermitRootLogin = lib.mkForce "prohibit-password";
            KexAlgorithms = [ sshKeyExchange ];
            CASignatureAlgorithms = "ssh-ed25519";
            HostKeyAlgorithms = "ssh-ed25519";
            PubkeyAcceptedAlgorithms = "ssh-ed25519";
          };
        };
      })
    ];
  };
in
{
  # Keep the native installer target separate from desktop-specific builds.
  flake.nixosConfigurations.raspberry-pi-emulated = nixosConfigurations.raspberry-pi.extendModules {
    modules = [ { system.packageBuild.buildSystem = buildPlatform; } ];
  };
  flake.packages.aarch64-linux.raspberry-pi-installer = installer.config.system.build.sdImage;
  perSystem =
    {
      config,
      myLib,
      pkgs,
      system,
      ...
    }:
    let
      backup = ../../../nixos/desktop/local/homelab;
      policy = myLib.ssh.postQuantum;
      sshConfig = policy.clientConfig {
        inherit pkgs target;
        name = "pi-deployment";
        identityFile = "~/.ssh/id_mldsa87_pi_deploy";
      };
    in
    {
      packages =
        lib.optionalAttrs (system == buildPlatform) {
          raspberry-pi-provision = myLib.writers.writeShellApplication { inherit pkgs; } {
            name = "raspberry-pi-provision";
            runtimeInputs = [ config.packages.desktop-nixos-anywhere ];
            text = ''
              ${requireDesktop}
              ${configureArmBuilder}

              for argument in "$@"; do
                case "$argument" in
                --|--build-on|--build-on=*|--build-on-remote)
                  echo "This command always builds on ${buildHost}." >&2
                  exit 2
                  ;;
                esac
              done

              exec nixos-anywhere --build-on local \
                --ssh-option StrictHostKeyChecking=yes \
                --ssh-option KexAlgorithms=${sshKeyExchange} \
                "$@" --option store daemon --option builders ""
            '';
          };

          raspberry-pi-operation = myLib.writers.writeShellApplication { inherit pkgs; } {
            name = "raspberry-pi-operation";
            runtimeInputs = [
              (policy.package pkgs)
              pkgs.coreutils
              pkgs.nh
            ];
            text = ''
              action="''${1:?expected an nh os action}"
              shift

              ${requireDesktop}
              ${configureArmBuilder}

              kernel_paths="$(nix eval --raw --accept-flake-config --no-write-lock-file \
                ".#nixosConfigurations.${configuration}.config.boot.kernelPackages.kernel" \
                --apply 'kernel: builtins.concatStringsSep "\n" [ kernel.out.outPath kernel.modules.outPath ]')"
              mapfile -t kernel_outputs <<< "$kernel_paths"

              # Check both runtime outputs even if they are already local. A missing
              # kernel or modules output would trigger a full ARM kernel build.
              nix path-info --store ${vendorCache.url} "''${kernel_outputs[@]}" >/dev/null
              nix copy --from ${vendorCache.url} \
                --extra-trusted-public-keys \
                '${vendorCache.key}' \
                "''${kernel_outputs[@]}"

              target_options=()
              if [[ "$action" == build ]]; then
                target_options+=(--diff never)
              else
                target_options+=(--target-host root@${target.address})
                # NH also uses these options when copying the realized closure.
                export NH_SSHOPTS="${policy.nhSshOptions sshConfig}"
              fi
              nh_options=(
                "''${target_options[@]}"
                --builders "" --elevation-strategy none --accept-flake-config --no-write-lock-file
                "$@"
              )
              if [[ "$action" != switch ]]; then
                exec nh os "$action" "''${nh_options[@]}" ".#${configuration}"
              fi

              # switch-to-configuration writes the boot menu before it activates,
              # so a generation that cuts the Pi off would also be the one it
              # boots after a power cycle or watchdog reset. Activate first, then
              # add the boot entry for that same store path over a new
              # connection, which only a reachable Pi accepts. Use switch again
              # once the Pi can roll back a failed boot by itself.
              links="$(mktemp -d)"
              trap 'rm -rf "$links"' EXIT
              if ! nh os test "''${nh_options[@]}" --out-link "$links/system" ".#${configuration}"; then
                echo "The build or activation failed, or the Pi became unreachable. Its boot menu is unchanged, so a restart returns to the previous generation. Fix the failure and deploy again." >&2
                exit 1
              fi
              system="$(readlink -e "$links/system")"
              if ! nh os boot "''${nh_options[@]}" "$system"; then
                echo "The Pi runs the new generation, but its boot menu was not updated, so a restart may return to the previous one. Fix the failure and deploy again." >&2
                exit 1
              fi
            '';
          };
        }
        // {
          raspberry-pi-backup-restore = myLib.writers.writeShellApplication { inherit pkgs; } {
            name = "raspberry-pi-backup-restore";
            runtimeInputs = [
              pkgs.coreutils
              pkgs.zstd
            ];
            text =
              myLib.templates.renderText
                {
                  name = "raspberry-pi-backup-restore.sh";
                  text = builtins.readFile (backup + "/homebridge-backup-restore.sh");
                }
                {
                  openssl = lib.getExe' (lib.getBin pkgs.openssl_4_1) "openssl";
                  signer = backup + "/homebridge-backup-signer.pem";
                };
          };
        };
    };
}
