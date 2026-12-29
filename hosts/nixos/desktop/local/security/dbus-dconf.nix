_: {
  security.dbusDconfBaseline = {
    enable = true;
    # User applications are exported through overlapping Nix profiles and XDG
    # service directories.
    userImplementation = "dbus";
  };

  # Preserve the conventional per-user writable database. This owner-managed
  # workstation has no centrally mandated GSettings values or locks: desktop
  # preferences belong in Home Manager or the user's dconf database, not in a
  # system-wide policy that could unexpectedly override the session.
  programs.dconf.profiles.user.enableUserDb = true;
}
