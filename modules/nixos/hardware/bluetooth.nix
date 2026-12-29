{
  config,
  lib,
  pkgs,
  ...
}:
let
  disableBluetoothPairing = (import ../.runtime-packages.nix pkgs).bluetoothPairing;

in
{
  hardware.bluetooth = {
    enable = lib.mkDefault true;
    powerOnBoot = lib.mkDefault true;

    # SAP exposes a legacy SIM-access service that desktops rarely need.
    # Keep all ordinary input, audio, OBEX, and PAN capabilities available.
    disabledPlugins = [ "sap" ];

    settings.General = {
      # Keep BR/EDR for established audio/input devices and LE for modern
      # peripherals. BlueZ uses the adapter's actual supported transports.
      ControllerMode = lib.mkDefault "dual";
      MultiProfile = lib.mkDefault "multiple";

      # Use resolvable private addresses for LE without rejecting peers that
      # retain their identity address. This is the privacy/interoperability
      # balance recommended for a general-purpose dual-mode desktop.
      Privacy = lib.mkDefault "device";

      # Do not leave the radio open to unsolicited pairing. Blueman and
      # bluetoothctl can deliberately enable pairing when adding a device.
      AlwaysPairable = lib.mkDefault false;
      PairableTimeout = lib.mkDefault 60;

      # Require explicit local consent before a peer replaces an existing
      # Just Works bond. Keep Secure Connections available where supported;
      # do not force `only`, which would need an inventory of every legacy
      # peripheral before it could be a safe shared policy.
      JustWorksRepairing = lib.mkDefault "confirm";
      SecureConnections = lib.mkDefault "on";

      # Experimental BlueZ interfaces and kernel feature flags are unsuitable
      # as a shared desktop default.
      Experimental = lib.mkDefault false;
      Testing = lib.mkDefault false;
    };

    input.General = {
      # Classic HID devices must already be bonded. Leave LE's automatic
      # security upgrade enabled for compatibility with modern peripherals.
      ClassicBondedOnly = lib.mkDefault true;
      LEAutoSecurity = lib.mkDefault true;
    };
  };

  # Blueman provides a regular-user pairing and device-management flow.
  services.blueman.enable = lib.mkDefault config.hardware.bluetooth.enable;

  # BlueZ defaults every powered adapter to Pairable=true.  AlwaysPairable
  # only controls whether pairing is accepted without an agent, so enforce the
  # stricter default after bluetoothd has registered every adapter.  This does
  # not disable the radio or discovery, and a user can still deliberately turn
  # pairing on through Blueman or bluetoothctl when adding a device.
  systemd.services.bluetooth-disable-pairing = lib.mkIf config.hardware.bluetooth.enable {
    description = "Disable unsolicited Bluetooth pairing";
    wantedBy = [ "bluetooth.target" ];
    requires = [ "bluetooth.service" ];
    after = [ "bluetooth.service" ];
    partOf = [ "bluetooth.service" ];

    serviceConfig = {
      Type = "oneshot";
      # BlueZ may publish its D-Bus adapter well after bluetoothd starts while
      # USB firmware initializes. The helper blocks on InterfacesAdded.
      ExecStart = "${lib.getExe disableBluetoothPairing} --timeout 45";
      TimeoutStartSec = "50s";
      Restart = "on-failure";
      RestartSec = "10s";
      CapabilityBoundingSet = "";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      ProtectKernelTunables = true;
      ProtectControlGroups = true;
      RestrictAddressFamilies = [ "AF_UNIX" ];
    };
  };

  # PipeWire/WirePlumber owns Bluetooth audio. Preserve its adaptive codec
  # selection and headset-profile handling, but prevent private audio from
  # unexpectedly falling back to speakers when Bluetooth playback disappears.
  services.pipewire.wireplumber.extraConfig."10-bluetooth-policy" =
    lib.mkIf
      (
        config.hardware.bluetooth.enable
        && config.services.pipewire.enable
        && config.services.pipewire.wireplumber.enable
      )
      {
        "wireplumber.settings" = {
          "bluetooth.autoswitch-to-headset-profile" = true;
          "bluetooth.profile-preference" = "quality";
          "bluetooth.use-persistent-storage" = true;
          "device.routes.mute-on-bluetooth-playback-removed" = true;
        };
      };
}
