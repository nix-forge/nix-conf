{ modules, inputs, ... }:
let
  user = "ianmh";
in
{
  system = "x86_64-linux";
  hostName = "desktop";

  nixpkgsArgs = (import ./local/package-policy.nix { }).lib.targetPackagePolicy inputs;

  modules = with modules; [
    ## Base system
    { system.primaryUser = user; }
    system-primary-user
    base-kernel
    base-wordlist
    determinate
    flakehub-login
    nixSeal
    nix-settings
    cache
    registry
    chromium-policies
    security-apparmor
    security-clamav
    security-dbus-dconf
    security-keyring
    security-kernel
    security-pam
    security-pki
    security-polkit
    security-sudo
    security-usbguard
    security-virtualization

    ## Boot and hardware
    boot-generic
    boot-console
    boot-secure-boot
    boot-systemd
    hardware-bluetooth
    hardware-firmware
    hardware-graphics
    hardware-networking
    network-wireless
    network-scoped-ingress
    network-performance
    network-resolved
    network-wireguard
    network-blocking
    network-fail2ban
    hardware-sound
    hardware-ssd
    hardware-iocost
    system-activation-safety
    home-manager-conflicts
    system-journald
    system-nix-daemon
    network-iwd-profiles
    hardware-storage
    hardware-tpm
    hardware-zram
    yubikey
    gaming

    ## Desktop and services
    # Apply the same Stylix roles before login as the Home Manager desktop.
    # This covers system GTK/Qt programs and provides the primary Fontconfig
    # aliases for every account on the machine.
    stylix
    fonts
    desktop-envs-hyprland
    desktop-envs-interactive
    display-managers-noctalia
    locale-timesync
    services-runners
    services-nginx-post-quantum
    ssh
    services-ssh-post-quantum
    virtualisation-libvirt

  ];

  homes.${user} = {
    # Attach the complete home profile to the installed workstation.
    config = "${user}@desktop";
    user = {
      description = "IanHollow";
      # OpenSSH evaluates remote commands with the account's login shell, so
      # use Bash here as well as in interactive terminal sessions.
      shell = inputs.nixpkgs.legacyPackages.x86_64-linux.bashInteractive;
    };
  };
}
