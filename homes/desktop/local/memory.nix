{
  xdg.configFile = {
    # The shell is essential to the session, not an ordinary application.
    "systemd/user/noctalia.service.d/60-memory.conf".text = ''
      [Service]
      Slice=session.slice
      MemoryLow=256M
    '';

    # Hyprlock normally inherits hypridle's cgroup. Put idle/lock handling in
    # the protected session slice, including when no lock window exists yet.
    "systemd/user/hypridle.service.d/60-memory.conf".text = ''
      [Service]
      Slice=session.slice
      MemoryLow=128M
    '';
  };
}
