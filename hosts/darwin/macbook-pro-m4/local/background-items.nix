{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  fixes = import ../../../../overlays/temporary { inherit inputs lib; };
  directory = "/Library/Application Support/Nix Background Items";
  launcherPath = name: "${directory}/${name}";
  launcher = pkgs.writeText "background-item-shell" ''
    #!/bin/sh
    exec /bin/sh "$@"
  '';
  userServices = {
    atuin-daemon = "Atuin Shell History";
    bitwarden = "Bitwarden Login";
    classic-mouse-scroll = "Classic Mouse Scroll";
    dev-worktree-report = "Git Worktree Report";
    feishin-navidrome-tunnel = "Feishin Navidrome SSH Tunnel";
    git-maintenance-daily = "Git Maintenance Daily";
    git-maintenance-hourly = "Git Maintenance Hourly";
    git-maintenance-weekly = "Git Maintenance Weekly";
    handy = "Handy Dictation";
    macos-application-lifecycle = "Nix Application Monitor";
    nix-seal = "Nix Seal User Secrets";
    quiet-indicator = "Quiet Indicator";
    rift = "Rift Window Manager";
    t3code = "T3 Code Server";
    t3code-phone-tunnel = "T3 Code Phone SSH Tunnel";
  };
  systemServices = {
    activate-system = "Nix Darwin System Activation";
    macos-application-registry = "Nix Application Registry";
    ssh-post-quantum = "Post-Quantum SSH Server";
  }
  // lib.optionalAttrs (config.nixSeal.directory != null) { nix-seal = "Nix Seal System Secrets"; };
  paths = map launcherPath (lib.attrValues userServices ++ lib.attrValues systemServices);
in
{
  home-manager.users.${config.system.primaryUser} = {
    imports = [ (fixes.apply "home-manager-named-boot-launchers" inputs.home-manager) ];

    launchd.agents = lib.mapAttrs (_: name: { launcher.bootPath = launcherPath name; }) userServices;
  };

  # launchd uses Program as the executable and passes the existing argument
  # vector to it. The script delegates to the same POSIX shell.
  launchd.daemons = lib.mapAttrs (_: name: {
    serviceConfig.Program = launcherPath name;
  }) systemServices;

  # Keep the executable on the startup volume so the existing shell command
  # can wait for the encrypted Nix store even at boot.
  system.activationScripts.extraActivation.text = ''
    backgroundItems=${lib.escapeShellArg directory}
    if [[ -L "$backgroundItems" || ( -e "$backgroundItems" && ( ! -d "$backgroundItems" || ! -O "$backgroundItems" ) ) ]]; then
      printf >&2 'Unexpected background item directory %s\n' "$backgroundItems"
      exit 1
    fi
    /usr/bin/install -d -o root -g wheel -m 0755 "$backgroundItems" || exit 1
    backgroundLaunchers=(${lib.escapeShellArgs paths})
    for backgroundItem in "''${backgroundLaunchers[@]}"; do
      if [[ -L "$backgroundItem" || ( -e "$backgroundItem" && ( ! -f "$backgroundItem" || ! -O "$backgroundItem" ) ) ]]; then
        printf >&2 'Unexpected background item launcher %s\n' "$backgroundItem"
        exit 1
      fi
    done
    for backgroundItem in "''${backgroundLaunchers[@]}"; do
      /usr/bin/install -C -S -o root -g wheel -m 0555 ${launcher} "$backgroundItem" || exit 1
    done
  '';
}
