{ config, ... }: {
  home.preserveForeignLinks = {
    targets = map (target: "${config.xdg.configHome}/${target}") [
      "hypr/hyprland.lua"
      "opencode/opencode.json"
      # Retire foreign preview links only after preserving them, before Home
      # Manager installs the managed units.
      "systemd/user/app-codex.slice"
      "systemd/user/codex-pressure.service"
    ];
    # VS Code settings, default and per profile.
    namePatterns = [
      ".*/User/settings[.]json"
      ".*/User/profiles/[^/]+/settings[.]json"
    ];
  };
}
