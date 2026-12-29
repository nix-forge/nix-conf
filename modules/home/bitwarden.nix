{
  config,
  lib,
  myLib,
  pkgs,
  ...
}:
let
  writeShellScript = myLib.writers.writeShellScript { inherit pkgs; };
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
  cfg = config.programs.bitwardenDesktop;
  render = myLib.templates.renderText;
  darwinAppPath = "${config.home.homeDirectory}/${config.targets.darwin.copyApps.directory}/Bitwarden.app";
  startApp = writeShellScript "bitwarden-start" (
    render {
      name = "start-app.sh.in";
      text = ''
        # shellcheck shell=bash
        /bin/wait4path @app@ && exec /usr/bin/open -gj -a @app@
      '';
    } { app = lib.escapeShellArg darwinAppPath; }
  );

in
{
  imports = [ ./macos/application-capabilities.nix ];
  options.programs.bitwardenDesktop = {
    package = lib.mkOption {
      type = lib.types.package;
      internal = true;
      default =
        if isDarwin && pkgs ? bitwarden-desktop-bin then
          pkgs.bitwarden-desktop-bin
        else
          pkgs.bitwarden-desktop;
      description = "Bitwarden desktop package used by the app and browser-integration bridge.";
    };

    startAtLogin = lib.mkEnableOption "starting Bitwarden's browser-integration bridge at login";
  };

  config = {
    assertions = [
      {
        assertion = !isDarwin || !cfg.startAtLogin || config.targets.darwin.copyApps.enable;
        message = "programs.bitwardenDesktop.startAtLogin requires targets.darwin.copyApps.enable on Darwin.";
      }
    ];
    macos.applicationCapabilities.apps.bitwarden = lib.mkIf isDarwin {
      enable = lib.mkDefault true;
      bundle = "Bitwarden.app";
      bundleId = "com.bitwarden.desktop";
      features.browserIntegration = {
        enable = lib.mkDefault true;
        service = "browser-integration";
        reason = "Unlock the selected browser extension using the desktop biometric bridge";
        source = "https://contributing.bitwarden.com/getting-started/clients/browser/biometric/";
        instruction = "Enable the desktop/native-messaging integration and user biometrics, then unlock the chosen extension using Touch ID. Do not grant Full Disk Access or Accessibility for this feature.";
      };
    };

    home.packages = [
      pkgs.bitwarden-cli
      cfg.package
    ];

    # Browser biometric unlock needs the desktop native-messaging bridge to be
    # alive. The --autostart path honors Bitwarden's own "Start to tray" setting
    # without granting the application any additional privilege.
    xdg.configFile."autostart/bitwarden.desktop" = lib.mkIf (isLinux && cfg.startAtLogin) {
      text = ''
        [Desktop Entry]
        Type=Application
        Name=Bitwarden
        Comment=Start the Bitwarden browser integration bridge
        Exec=${lib.getExe cfg.package} --autostart
        Terminal=false
        X-GNOME-Autostart-enabled=true
      '';
    };

    # A stable, real application copy preserves LaunchServices, Keychain, and
    # native-messaging behavior. It also prevents a launch agent from pointing
    # at a generation-specific Nix store path.
    targets.darwin.copyApps.enable = lib.mkIf isDarwin (lib.mkDefault true);

    # Order agent setup after the copy. The agent waits for the path at login.
    home.activation.setupLaunchAgents = lib.mkIf (isDarwin && cfg.startAtLogin) (
      lib.hm.dag.entryAfter [ "copyApps" ] (lib.mkDefault "")
    );

    launchd.agents.bitwarden = lib.mkIf (isDarwin && cfg.startAtLogin) {
      enable = true;
      domain = "gui";
      config = {
        ProgramArguments = [ (toString startApp) ];
        RunAtLoad = true;
        KeepAlive = false;
        ProcessType = "Interactive";
      };
    };
  };
}
