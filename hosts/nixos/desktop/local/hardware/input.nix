{ pkgs, ... }: {
  # Let the active local session configure the Pulsar X2 V2 Mini, by cable
  # (f507) or through its receiver (f508). Other brands share the vendor ID, so
  # match the products too. Run before 73-seat-late.rules so logind applies the
  # ACL; `services.udev.extraRules` would run too late.
  services.udev.packages = [
    (pkgs.writeTextDir "lib/udev/rules.d/70-pulsar.rules" ''
      SUBSYSTEM=="hidraw", ATTRS{idVendor}=="3554", ATTRS{idProduct}=="f507|f508", TAG+="uaccess"
    '')
  ];
}
