# Motion scenes: video playback over the rotating wallpaper, stopped while the
# session is locked.
{
  lib,
  myLib,
  options,
  pkgs,
  control,
}:
let
  writeShellApplication = myLib.writers.writeShellApplication { inherit pkgs; };
  motionService = "desktop-wallpaper-motion.service";
  motionUnlocked = writeShellApplication {
    name = "desktop-wallpaper-unlocked";
    text = ''
      state=$(${lib.getExe' pkgs.systemd "busctl"} --user --timeout=2s call \
        org.freedesktop.ScreenSaver /org/freedesktop/ScreenSaver org.freedesktop.ScreenSaver GetActive) || exit 1
      [[ "$state" == 'b false' ]]
    '';
  };
in
lib.mkMerge [
  # The idle module is optional; motion scenes assert that it is enabled.
  (lib.optionalAttrs (options.desktop ? idle) {
    desktop.idle = {
      lockCommands = [
        "${lib.getExe' pkgs.systemd "systemctl"} --user --no-block stop ${motionService}"
      ];
      unlockCommands = [
        "${lib.getExe' pkgs.systemd "systemctl"} --user --no-block start ${motionService}"
      ];
    };
  })

  {
    systemd.user.services.desktop-wallpaper-motion = {
      Unit = {
        Description = "Play the selected local wallpaper scene";
        After = [
          "awww.service"
          "hypridle.service"
        ];
        BindsTo = [ "awww.service" ];
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        Type = "exec";
        ExecCondition = lib.getExe motionUnlocked;
        ExecStart = "${control} play";
        TimeoutStopSec = 5;
      };
    };
  }
]
