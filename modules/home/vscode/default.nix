{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.vscode;
in
{
  key = "nix-conf/vscode/homeManager";
  imports = [
    ../macos/applications.nix
    ./settings.nix
    ./remote.nix
    ./keybinds.nix
  ];

  options.programs.vscode.passwordStore = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = if pkgs.stdenv.hostPlatform.isLinux then "gnome-libsecret" else null;
    description = ''
      Electron password storage backend for the default VS Code package.
      Linux defaults to the Secret Service API because automatic detection
      misses desktops such as Hyprland. Set null to use automatic detection.
      A custom programs.vscode.package must configure its own launcher flags.
    '';
  };

  config.macos.applications.commands.code = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    bundle = "Visual Studio Code.app";
    executable = "Contents/Resources/app/bin/code";
  };

  config.programs.vscode = {
    enable = true;
    # Keep argv.json writable: VS Code updates crash-reporting metadata there.
    # The package's supported launcher option covers CLI and desktop launches.
    package = lib.mkDefault (
      if cfg.passwordStore == null then
        pkgs.vscode
      else
        pkgs.vscode.override (old: {
          commandLineArgs = lib.concatStringsSep " " [
            (old.commandLineArgs or "")
            (lib.escapeShellArg "--password-store=${cfg.passwordStore}")
          ];
        })
    );
    # Home Manager merges declared values into the writable profile so VS Code
    # can persist its own settings and migrations.
    profiles.default.mutableUserSettings = lib.mkDefault true;
    profiles.default.userSettings = {
      # Nix owns updates. Declare this once for local and Remote SSH settings.
      "update.mode" = "none";
      "extensions.autoCheckUpdates" = false;
      # VS Code 1.142 migrates the old boolean at startup, which requires a
      # writable settings file. Emit the value accepted by the selected editor.
      "extensions.autoUpdate" =
        if lib.versionAtLeast cfg.extensionCompatibilityVersion "1.142" then "off" else false;
    };
  };
}
