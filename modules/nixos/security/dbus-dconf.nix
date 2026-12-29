{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.security.dbusDconfBaseline;
in
{
  options.security.dbusDconfBaseline = {
    enable = lib.mkEnableOption ''
      the D-Bus Broker and dconf desktop-integration baseline
    '';

    userImplementation = lib.mkOption {
      type = lib.types.enum [
        "broker"
        "dbus"
      ];
      default = "broker";
      description = ''
        Message bus implementation for user sessions. The system bus always
        uses dbus-broker. Select the reference daemon when applications export
        the same service through several profiles, which it resolves by search
        precedence instead of reporting duplicates.
      '';
    };
  };

  # Service modules also install packages in system.path. Merge their D-Bus
  # directories so the broker sees each activation file once. buildEnv checks
  # colliding contents and fails instead of choosing a conflicting policy.
  options.services.dbus.packages = lib.mkOption {
    apply =
      packages:
      if cfg.enable then
        [
          (pkgs.buildEnv {
            name = "dbus-service-directories";
            paths = map toString (lib.unique packages);
            pathsToLink = [
              "/etc/dbus-1/system.d"
              "/share/dbus-1/system.d"
              "/share/dbus-1/system-services"
              "/etc/dbus-1/session.d"
              "/share/dbus-1/session.d"
              "/share/dbus-1/services"
            ];
          })
        ]
      else
        packages;
  };

  config = lib.mkIf cfg.enable {
    # Keep the dbus package's own socket-activated user unit.
    systemd.user.services = lib.mkIf (cfg.userImplementation == "dbus") {
      dbus-broker = {
        enable = false;
        aliases = lib.mkForce [ ];
      };
      dbus.restartTriggers = [ config.environment.etc."dbus-1".source ];
    };

    services.dbus = {
      enable = true;

      # dbus-broker is the Linux-native, specification-compatible broker. It
      # provides resource accounting and audit logging while preserving the
      # standard system and session bus interfaces expected by desktop software.
      implementation = "broker";

      # Enable D-Bus/AppArmor mediation when the kernel and profiles support
      # it, but do not make the message bus unavailable during an ordinary
      # AppArmor rollout or recovery boot. `required` belongs only in a fully
      # profiled, tested appliance configuration.
      apparmor = "enabled";
    };

    # dconf supplies the GSettings backend and its session-activated service.
    # The NixOS module installs the required D-Bus activation metadata and
    # GIO module; no hand-written activation service is needed.
    programs.dconf.enable = true;

    # Do not add broad custom D-Bus XML allow rules here. The system bus is a
    # security boundary: each enabled service must ship its own narrow policy
    # and use Polkit or service-level authorization for privileged operations.
    # The user session bus is owned by its logged-in user, so D-Bus policy does
    # not substitute for sandboxing or portals. Existing portal, Polkit,
    # keyring, and UDisks modules remain the appropriate owners of their D-Bus
    # activation metadata and authorization policy.
  };
}
