{
  lib,
  myLib,
  pkgs,
  ...
}:
let
  device = import ./.device.nix;
  profiles = import ./.profiles.nix { inherit lib; };
  publisher = pkgs.workstation-runtime.wootingProfileShare;
  shareExe = lib.getExe publisher;
  validateExport =
    name: settings:
    let
      json = pkgs.writeText "${name}.json" (builtins.toJSON settings + "\n");
    in
    pkgs.runCommand "${name}-validated.json" { } ''
      ${shareExe} validate --profile ${json}
      ln -s ${json} "$out"
    '';
  validatedWork = validateExport "wooting-mac-work" profiles.macWork;
  shareWork = myLib.writers.writeShellApplication { inherit pkgs; } {
    name = "wooting-mac-work";
    text = ''
      exec ${shareExe} "$@" --profile ${validatedWork}
    '';
  };

  startup = (builtins.head profiles.onboard).profile;
  onboardProfiles =
    assert lib.assertMsg (
      startup.remap != null
      && lib.all (
        entry:
        if entry.profile.remap == null then
          (entry.inheritsKeymap or null) == startup.name
        else
          !(entry ? inheritsKeymap)
      ) profiles.onboard
    ) "Inherited Wooting keymaps must refer to the explicit keymap in the first onboard slot.";
    lib.imap1 (
      slot: entry:
      let
        id = lib.toLower entry.profile.name;
      in
      {
        inherit (entry.profile) name;
        inherit slot;
        file = "onboard/${toString slot}-${id}.json";
        path = validateExport "wooting-onboard-${id}" entry.profile;
      }
      // lib.optionalAttrs (entry ? inheritsKeymap) { inherit (entry) inheritsKeymap; }
    ) profiles.onboard;
  manifest = (pkgs.formats.json { }).generate "wooting-setup.json" {
    device = device.settings;
    onboard = map (entry: removeAttrs entry [ "path" ]) onboardProfiles;
  };
  commands = pkgs.linkFarm "wooting-profile-commands" [
    {
      name = "wooting-mac-work";
      path = lib.getExe shareWork;
    }
    {
      name = "wooting-profile-share";
      path = shareExe;
    }
  ];
  renderLayout = workProfile: import ./.layout.nix { inherit pkgs workProfile; };
  exports = pkgs.linkFarm "wooting-80he-profiles" (
    [
      {
        name = "01-typing.json";
        path = validateExport "wooting-typing" profiles.typing;
      }
      {
        name = "02-mac-work.json";
        path = validatedWork;
      }
      {
        name = "setup.json";
        path = manifest;
      }
      {
        name = "bin";
        path = commands;
      }
      {
        name = "README.md";
        path = ./README.md;
      }
      {
        name = "layout.html";
        path = renderLayout profiles.macWork;
      }
      {
        name = "onboard/layout.html";
        path = renderLayout startup;
      }
    ]
    ++ map (entry: {
      name = entry.file;
      inherit (entry) path;
    }) onboardProfiles
  );
in
{
  # Nixpkgs installs its sandbox-preserving Wootility wrapper with seat-scoped HID access.
  hardware.wooting.enable = true;

  # The host USBGuard policy separately authorizes the exact keyboard descriptors.
  services.usbguard.rules = lib.mkAfter (builtins.readFile ./usbguard.rules);

  # The remapper uses the keyboard event interface and uinput on the active seat.
  # Run before 73-seat-late.rules so logind applies the ACLs.
  boot.kernelModules = [ "uinput" ];
  services.udev.packages = [
    (pkgs.writeTextDir "lib/udev/rules.d/70-work-keyboard.rules" ''
      SUBSYSTEM=="input", KERNEL=="event*", ATTRS{idVendor}=="${device.input.vendor}", ATTRS{idProduct}=="${lib.concatStringsSep "|" device.input.productIds}", ENV{ID_INPUT_KEYBOARD}=="1", TAG+="uaccess"
      SUBSYSTEM=="misc", KERNEL=="uinput", TAG+="uaccess"
    '')
  ];

  # Wootility applies the bundle to firmware after the user selects the device and slots.
  environment.etc."wooting/profiles".source = exports;
  system.build.wootingProfiles = exports;
  system.build.wootingProfileShare = publisher;
  environment.systemPackages = [
    publisher
    shareWork
  ];
}
