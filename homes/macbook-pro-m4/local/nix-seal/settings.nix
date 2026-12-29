{ pkgs, ... }: {
  imports = [ ../../../shared/local/nix-seal.nix ];
  # Operator commands that read and seal homelab credentials with nix-seal.
  home.packages = [ pkgs.workstation-runtime.homelabCredentials ];
  nixSeal.secrets.desktop-homelab-hdd-recovery-key.mode = "0600";
}
