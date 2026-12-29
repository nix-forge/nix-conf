{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.quietIndicator;
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  package = pkgs.quiet-indicator;
  inherit (package) bundleId executable minimumMacOS;
  bundleName = package.meta.mainDarwinApp;
  appPath = "${config.home.homeDirectory}/${config.targets.darwin.copyApps.directory}/${bundleName}";
  usesAccessibility =
    app:
    lib.any (feature: feature.enable && feature.service == "accessibility") (
      lib.attrValues app.features
    );
in
{
  imports = [ ./application-capabilities.nix ];

  options.programs.quietIndicator = {
    enable = lib.mkEnableOption "hiding the macOS accessibility indicator for trusted applications";
    trustedApplications = lib.mkOption {
      type = lib.types.listOf (lib.types.strMatching "[A-Za-z0-9][A-Za-z0-9.-]*");
      default = map (app: app.bundleId) (
        lib.filter (app: app.enable && usesAccessibility app) (
          lib.attrValues config.macos.applicationCapabilities.apps
        )
      );
      defaultText = lib.literalMD ''
        the bundle identifiers of enabled `macos.applicationCapabilities.apps` entries
        that have an enabled feature with the `accessibility` service
      '';
      example = [ "com.example.WindowManager" ];
      description = ''
        Bundle identifiers whose use of accessibility shows neither the Live
        Activity nor the fallback menu bar icon. By default, declaring the
        accessibility capability for an application also trusts it here. macOS
        matches only the identifier, not the signature of the application.
      '';
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        assertions = [
          (lib.hm.assertions.assertPlatform "programs.quietIndicator" pkgs lib.platforms.darwin)
          {
            assertion = !isDarwin || config.targets.darwin.copyApps.enable;
            message = "programs.quietIndicator requires a canonical copied application for macOS permission attribution.";
          }
          {
            assertion = cfg.trustedApplications != [ ];
            message = "programs.quietIndicator.trustedApplications must name at least one application.";
          }
        ];
      }
      (lib.mkIf isDarwin {
        home.packages = [ package ];
        targets.darwin.copyApps.enable = lib.mkDefault true;

        macos.applicationCapabilities.apps.quiet-indicator = {
          enable = true;
          bundle = bundleName;
          inherit bundleId;
          features.indicatorPreferences = {
            enable = true;
            service = "protected-files";
            minimumOS = lib.toInt (lib.versions.major minimumMacOS);
            reason = "Change which applications show the accessibility indicator and whether its fallback icon is allowed";
            source = "https://developer.apple.com/documentation/foundation/nsurl/startaccessingsecurityscopedresource()";
            instruction = "Allow the folder and the file that Quiet Indicator asks for after activation, then confirm that the indicator disappears while the trusted applications run.";
          };
        };

        launchd.agents.quiet-indicator = {
          enable = true;
          domain = "gui";
          restartTriggers = [ package ];
          config = {
            ProgramArguments = [
              "${appPath}/Contents/MacOS/${executable}"
              "--run"
              "--trust"
            ]
            ++ cfg.trustedApplications;
            RunAtLoad = true;
            # Also starts the agent again after it was granted access.
            KeepAlive.SuccessfulExit = false;
            # The app replaces this file whenever access is granted.
            WatchPaths = [ "${config.home.homeDirectory}/Library/Preferences/${bundleId}.access.plist" ];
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
