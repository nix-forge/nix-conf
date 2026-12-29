let
  mouse = import ../../../../homes/shared/local/mouse.nix;
in
{
  # Handy owns dictation globally; Fn must not launch a second recognizer.
  system.defaults.hitoolbox.AppleFnUsageType = "Do Nothing";

  # Tracking speed is a plain multiplier only while acceleration is off. macOS
  # reads both at login.
  system.defaults.".GlobalPreferences"."com.apple.mouse.scaling" = mouse.speed;

  macos.preferences = {
    customUserPreferences.NSGlobalDomain."com.apple.mouse.linear" = true;
    motion = "instant";
    instantPrivateDefaults = true;
    showBatteryPercentage = false;
    showSiriInMenuBar = false;
    showPasswordsInMenuBar = false;
    showSpotlightInMenuBar = false;
    cleanupLegacyDefaults = true;
  };
}
