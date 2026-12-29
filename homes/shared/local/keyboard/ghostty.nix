{ config, lib, ... }:
let
  workspaces = builtins.fromJSON (builtins.readFile ./workspaces.json);
in
{
  config =
    lib.mkIf (config.programs.ghostty.enable && (config.keyboard.macosShortcuts.enable or false))
      {
        # Send the original Meta letter to terminal programs with Control+Alt.
        programs.ghostty.settings.keybind = lib.mkAfter (
          map (
            workspace:
            let
              key = lib.toLower workspace;
            in
            "ctrl+alt+${key}=esc:${key}"
          ) workspaces.named
        );
      };
}
