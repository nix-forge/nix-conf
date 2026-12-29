let
  name = "Wooting Wooting 80HE";
in
{
  input = {
    inherit name;
    vendor = "31e3";
    productIds = [
      "1400"
      "1402"
    ];
    excludedNames = map (suffix: "${name} ${suffix}") [
      "System Control"
      "Consumer Control"
      "Mouse"
    ];
  };
  # Device-wide settings are applied in Wootility separately from profile imports.
  settings = {
    layout = "ANSI";
    pollingHz = 8000;
    nkro = true;
    gamepad = {
      mode = "Xbox Controller";
      # Wootility's reported gamepad interval enum.
      interval = 1;
    };
    invertNumLock = false;
    rgbSleep = {
      dimMinutes = 5;
      offMinutes = 10;
    };
    globalLightbar = {
      effect = "profile";
      start = 0;
      end = 9;
      type = 3;
      minNumberOfSplits = 5;
    };
  };
}
