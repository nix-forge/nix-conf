# The commands behind the feature: the preference policy, its settings launcher,
# the rotation chooser that services call, and the manual image importer.
{
  config,
  lib,
  myLib,
  pkgs,
}:
let
  writeShellApplication = myLib.writers.writeShellApplication { inherit pkgs; };
  writeBashTemplate = myLib.writers.writeBashTemplate { inherit pkgs; };
  inherit (pkgs.workstation-runtime) wallpaperTools;
  cfg = config.desktop.wallpaper;

  policyDefaults = pkgs.writeText "wallpaper-preferences.json" (
    builtins.toJSON {
      connections = lib.mapAttrs (_: connection: connection.enable) cfg.connections;
      inherit (cfg) categories personal;
    }
  );
  wallpaperPolicy = writeShellApplication {
    name = "desktop-wallpaper-policy";
    text = ''
      ${lib.getExe' wallpaperTools "wallpaper-policy"} \
        --catalog ${./wallpaper-catalog.json} --config ${policyDefaults} \
        --preferences ${lib.escapeShellArg "${config.xdg.stateHome}/desktop-wallpaper/preferences.json"} "$@"
      case "''${1:-}" in
      connection | category | source | personal)
        ${lib.getExe' pkgs.systemd "systemctl"} --user start --no-block desktop-wallpaper-rotate.service || true
        ;;
      esac
    '';
  };
  control = lib.getExe' wallpaperChooser "desktop-wallpaper-next";
  # The small launcher follows the managed command file across activations.
  # Its interface stays stable while the policy and Nix defaults change.
  wallpaperSettings = writeShellApplication {
    name = "desktop-wallpaper-settings";
    text = ''
      ${lib.optionalString (cfg.mode == "rotate") ''
        if [[ "''${1:-}" == scene ]]; then
          exec ${control} "$@"
        fi
      ''}
      # The configured, shell-quoted path can contain literal dollar signs.
      # shellcheck disable=SC2016
      exec ${lib.escapeShellArg "${config.xdg.configHome}/desktop-wallpaper/policy-command"} "$@"
    '';
  };

  awwwOutputs = lib.concatStringsSep "," cfg.rotation.outputs;
  wallpaperChooser = writeBashTemplate {
    name = "desktop-wallpaper-next";
    text = ''
      #!/usr/bin/env bash
      set -euo pipefail
      export PATH="@runtimePath@"
      exec @executable@ @policy@ "$@"
    '';
    dir = "bin";
    replacements = {
      runtimePath = lib.makeBinPath (
        [
          pkgs.awww
          pkgs.imagemagick
          pkgs.systemd
        ]
        ++ lib.optional cfg.motion.enable pkgs.mpvpaper
      );
      executable = lib.getExe' wallpaperTools "wallpaper-next";
      policy = pkgs.writeText "wallpaper-rotation-policy.json" (
        builtins.toJSON {
          inherit (cfg) directory;
          state = "${config.xdg.stateHome}/desktop-wallpaper";
          policyCommand = lib.getExe wallpaperPolicy;
          width = cfg.rotation.width;
          height = cfg.rotation.height;
          minAspectRatioScaled = builtins.div (cfg.rotation.width * 990) cfg.rotation.height;
          maxAspectRatioScaled = builtins.div (cfg.rotation.width * 1010) cfg.rotation.height;
          outputs = awwwOutputs;
          transition = cfg.rotation.transition;
          transitionDuration = toString cfg.rotation.transitionDuration;
          transitionFps = toString cfg.rotation.transitionFps;
          motion =
            if cfg.motion.enable then
              {
                outputs =
                  if cfg.rotation.outputs == [ ] then "ALL" else lib.concatStringsSep " " cfg.rotation.outputs;
              }
            else
              null;
        }
      );
    };
  };

  wallpaperImporter = writeShellApplication {
    name = "desktop-wallpaper-add";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.file
    ];
    inheritPath = false;
    text = ''
      exec ${lib.getExe' wallpaperTools "wallpaper-add"} ${lib.escapeShellArg cfg.directory} "$@"
    '';
  };
in
{
  inherit
    control
    wallpaperChooser
    wallpaperImporter
    wallpaperPolicy
    wallpaperSettings
    ;
}
