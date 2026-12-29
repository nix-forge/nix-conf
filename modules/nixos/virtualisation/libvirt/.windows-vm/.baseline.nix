{ lib, cfg }:
let
  mkRegistryKey = path: values: {
    inherit path;
    values = lib.mapAttrsToList (name: value: {
      inherit name value;
      kind =
        if builtins.isInt value then
          "DWord"
        else
          assert builtins.isString value;
          "String";
    }) values;
  };

  systemPolicy = "HKLM:\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Policies\\System";
  edgePolicy = "HKLM:\\SOFTWARE\\Policies\\Microsoft\\Edge";

  common = {
    "HKLM:\\SYSTEM\\CurrentControlSet\\Control\\FileSystem".LongPathsEnabled = 1;
    "HKLM:\\SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Power".HiberbootEnabled = 0;
    ${systemPolicy}.DisableAutomaticRestartSignOn = 1;

    "HKLM:\\SOFTWARE\\Policies\\Microsoft\\Windows\\DataCollection".AllowTelemetry = 1;
    "HKLM:\\SOFTWARE\\Policies\\Microsoft\\Windows\\GameDVR".AllowGameDVR = 0;
    "HKLM:\\SOFTWARE\\Policies\\Microsoft\\Windows\\System".EnableSmartScreen = 1;
    "HKLM:\\SOFTWARE\\Policies\\Microsoft\\Dsh".AllowNewsAndInterests = 0;
    "HKLM:\\SOFTWARE\\Policies\\Microsoft\\Windows\\DeliveryOptimization".DODownloadMode = 0;
    "HKLM:\\SOFTWARE\\Policies\\Microsoft\\Windows\\WindowsUpdate" = {
      ProductVersion = "Windows 11";
      TargetReleaseVersion = 1;
      TargetReleaseVersionInfo = cfg.installation.release;
      SetActiveHours = 1;
      ActiveHoursStart = cfg.maintenance.activeHoursStart;
      ActiveHoursEnd = cfg.maintenance.activeHoursEnd;
    };

    "HKCU:\\Software\\Policies\\Microsoft\\Windows\\CloudContent" = {
      DisableThirdPartySuggestions = 1;
      DisableTailoredExperiencesWithDiagnosticData = 1;
    };
    ${edgePolicy} = {
      SmartScreenEnabled = 1;
      SmartScreenPuaEnabled = 1;
    };
    "HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\GameDVR".AppCaptureEnabled = 0;
    "HKCU:\\Control Panel\\Desktop".ScreenSaveActive = "0";
  };

  headless = {
    ${edgePolicy} = {
      BackgroundModeEnabled = 0;
      StartupBoostEnabled = 0;
      HideFirstRunExperience = 1;
    };
    "HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Advanced" = {
      HideFileExt = 0;
      LaunchTo = 1;
      ShowTaskViewButton = 0;
      TaskbarAnimations = 0;
    };
    "HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Search".SearchboxTaskbarMode = 0;
    "HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize".EnableTransparency = 0;
    "HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\VisualEffects".VisualFXSetting = 2;
  };
in
{
  registryKeys = lib.mapAttrsToList mkRegistryKey (
    lib.recursiveUpdate common (lib.optionalAttrs (cfg.baseline.profile == "headless-runtime") headless)
  );

  # Windows Setup needs UAC during first logon. Bootstrap applies this key in
  # its own step after the retry task and operating-system baseline are in place.
  runtimeTokenPolicy = mkRegistryKey systemPolicy {
    EnableLUA = if cfg.administrator.disableUac then 0 else 1;
  };

  inherit (cfg.baseline) removeAppxPackages;
}
