{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.classicMouseScroll;
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  package = pkgs.classic-mouse-scroll;
  inherit (package) bundleId executable minimumMacOS;
  bundleName = package.meta.mainDarwinApp;
  appPath = "${config.home.homeDirectory}/${config.targets.darwin.copyApps.directory}/${bundleName}";
in
{
  imports = [ ./application-capabilities.nix ];

  options.programs.classicMouseScroll.enable = lib.mkEnableOption ''
    classic vertical scrolling for physical mouse wheels in the macOS GUI session
  '';

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        assertions = [
          (lib.hm.assertions.assertPlatform "programs.classicMouseScroll" pkgs lib.platforms.darwin)
          {
            assertion = !isDarwin || config.targets.darwin.copyApps.enable;
            message = "programs.classicMouseScroll requires a canonical copied application for macOS permission attribution.";
          }
        ];
      }
      (lib.mkIf isDarwin {
        home.packages = [ package ];
        targets.darwin.copyApps.enable = lib.mkDefault true;

        macos.applicationCapabilities.apps.classic-mouse-scroll = {
          enable = true;
          bundle = bundleName;
          inherit bundleId;
          features.wheelDirection = {
            enable = true;
            service = "accessibility";
            minimumOS = lib.toInt (lib.versions.major minimumMacOS);
            reason = "Modify vertical scroll events from a local mouse wheel";
            source = "https://developer.apple.com/documentation/coregraphics/quartz-event-services";
            instruction = "Open Classic Mouse Scroll to request access, wait a few seconds for its login agent to retry, then compare the mouse wheel with a two-finger trackpad gesture.";
          };
        };

        launchd.agents.classic-mouse-scroll = {
          enable = true;
          domain = "gui";
          restartTriggers = [ package ];
          config = {
            ProgramArguments = [
              "${appPath}/Contents/MacOS/${executable}"
              "--run"
            ];
            RunAtLoad = true;
            KeepAlive.SuccessfulExit = false;
            ThrottleInterval = 10;
            LimitLoadToSessionType = [ "Aqua" ];
            ProcessType = "Interactive";
          };
        };

        home.activation.setupLaunchAgents = lib.hm.dag.entryAfter [ "copyApps" ] (lib.mkDefault "");
      })
    ]
  );
}
