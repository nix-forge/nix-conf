{
  config,
  lib,
  options,
  pkgs,
  utils,
  ...
}:
let
  cfg = config.desktop.system;
in
{
  imports = [ ./session.nix ];

  options.desktop.system.enable = lib.mkEnableOption "services needed by an interactive standalone Wayland desktop";

  config = lib.mkIf cfg.enable {
    # GTK and libadwaita store several user-facing settings through dconf.
    # Keep the service system-wide while individual applications remain in
    # Home Manager, where they can be selected independently.
    programs.dconf.enable = lib.mkDefault true;

    services = {
      # Upower and power-profiles-daemon provide the D-Bus APIs used by Waybar
      # and ordinary desktop control panels. Do not enable TLP alongside this
      # module: it would compete for the same power policy.
      upower.enable = lib.mkDefault true;
      power-profiles-daemon.enable = lib.mkDefault true;

      # Mount authorization remains with UDisks and Polkit. The GTK4 file
      # manager itself is configured per-user by the Home Manager desktop
      # module. GVfs provides its volume monitor and virtual filesystems, and
      # Tumbler generates thumbnails on demand.
      gvfs.enable = lib.mkDefault true;
      tumbler.enable = lib.mkDefault true;
    };

    # Home Manager writes dconf settings through a private bus before login. GVFS
    # started there has no runtime directory, so its FUSE mount would land in the
    # home directory and outlive the bus.
    systemd.services = lib.optionalAttrs (options ? home-manager) (
      lib.mapAttrs' (
        name: _:
        lib.nameValuePair "home-manager-${utils.escapeSystemdPath name}" {
          environment.GVFS_DISABLE_FUSE = "1";
        }
      ) config.home-manager.users
    );

    # ddcutil needs i2c-dev and access to the display's DDC bus.
    hardware.i2c.enable = lib.mkDefault true;

    environment.systemPackages = [
      pkgs.ddcutil
      pkgs.wev
    ];
  };
}
