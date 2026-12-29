# Rotate mode: a copy of the current wallpaper for the login screen.
{
  config,
  lib,
  myLib,
  pkgs,
}:
let
  cfg = config.desktop.wallpaper;
  current = "${config.xdg.stateHome}/desktop-wallpaper/current";
  publish = myLib.writers.writeShellApplication { inherit pkgs; } {
    name = "desktop-wallpaper-publish";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.imagemagick
    ];
    text = ''
      target=${lib.escapeShellArg cfg.loginPicture}
      picture=
      if [[ -f ${lib.escapeShellArg current} ]]; then
        IFS= read -r picture <${lib.escapeShellArg current} || true
      fi
      if [[ ! -f "$picture" ]]; then
        exit 0
      fi
      partial=$(mktemp "$target.XXXXXX")
      trap 'rm -f -- "$partial"' EXIT
      # Encoding it again drops the metadata of the file, and gives the login screen one format.
      magick "''${picture}[0]" -auto-orient -resize '${toString cfg.rotation.width}x${toString cfg.rotation.height}^>' \
        -strip -quality 93 "jpeg:$partial"
      # mktemp made it private; the directory gave it the group of the login screen.
      chmod 0640 "$partial"
      mv -f -- "$partial" "$target"
    '';
  };
in
{
  systemd.user = {
    services.desktop-wallpaper-publish = {
      Unit = {
        Description = "Copy the current wallpaper for the login screen";
        PartOf = [ "graphical-session.target" ];
        After = [ "desktop-wallpaper-directories.service" ];
      };
      Service = {
        Type = "oneshot";
        ExecStart = lib.getExe publish;
        NoNewPrivileges = true;
      };
      # Once for the wallpaper of the last session; the path unit sees the later ones.
      Install.WantedBy = [ "graphical-session.target" ];
    };

    paths.desktop-wallpaper-publish = {
      Unit = {
        Description = "Watch the current wallpaper";
        PartOf = [ "graphical-session.target" ];
        After = [ "desktop-wallpaper-directories.service" ];
      };
      Path.PathChanged = current;
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
