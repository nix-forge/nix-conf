{ lib }:
let
  # Schema 15 ANSI 80HE typing profile. Retain its original native coordinates,
  # including the auxiliary positions used by that firmware export.
  typingSource = builtins.fromJSON (builtins.readFile ./typing.json);
  at = rowNr: colNr: value: {
    index = { inherit rowNr colNr; };
    inherit value;
  };
  # Native Wootility codes, not USB HID usages.
  leftModifiers = [
    (at 5 0 99) # Left Control
    (at 5 1 101) # Left Option
    (at 5 2 102) # Left Command
  ];
  rightMacModifiers = [
    (at 5 10 106) # Right Command
    (at 5 11 105) # Right Option
  ];
  leftNavigation = [
    (at 2 1 71) # Q: Home
    (at 2 2 79) # W: Up
    (at 2 3 74) # E: End
    (at 2 4 72) # R: Page Up
    (at 3 1 77) # A: Left
    (at 3 2 78) # S: Down
    (at 3 3 76) # D: Right
    (at 3 4 75) # F: Page Down
    (at 3 5 73) # G: Forward Delete
  ];
  profileSelectors = [
    (at 1 1 229) # P1
    (at 1 2 226) # P2
    (at 1 3 227) # P3
    (at 1 4 228) # P4
  ];
  atPosition = position: entry: position.index == entry.index;
  overlayRemaps =
    overrides: layer:
    builtins.filter (entry: !(builtins.any (position: atPosition position entry) overrides)) layer
    ++ builtins.filter (entry: entry.value != null) overrides;
  withLeftModifiers = layers: map (overlayRemaps leftModifiers) layers;
  inherit (typingSource) rgb;
  color = red: green: blue: { inherit red green blue; };
  black = color 0 0 0;
  fnColors = builtins.head rgb.layers;
  navigationColor = builtins.elemAt (builtins.elemAt fnColors 2) 8; # I: Up
  colorLayer = paint: layer: lib.imap0 (row: lib.imap0 (col: paint (at row col null))) layer;
  hasPosition = positions: position: builtins.any (atPosition position) positions;
  paintNavigation =
    position: original: if hasPosition leftNavigation position then navigationColor else original;
  typing = typingSource // {
    remap = withLeftModifiers typingSource.remap;
  };
  macWork = typingSource // {
    name = "Mac Work";
    desc = "Command beside Space; Control + Option manages windows. See keyboard-workflow.md.";
    # Keep the native share payload and its established right-hand modifiers.
    remap = [
      (overlayRemaps (leftModifiers ++ rightMacModifiers) (builtins.elemAt typingSource.remap 0))
      (overlayRemaps (leftModifiers ++ rightMacModifiers ++ leftNavigation) (
        builtins.elemAt typingSource.remap 1
      ))
    ];
    rgb = rgb // {
      layers = [ (colorLayer paintNavigation fnColors) ];
    };
  };

  # These native layout conventions are shared by the onboard profiles.
  onboardMain = overlayRemaps [
    (at 0 14 107)
    (at 3 18 90)
    (at 3 19 91)
    (at 3 20 92)
    (at 4 12 null)
    (at 4 13 242)
    (at 5 4 null)
    (at 5 8 null)
  ] (builtins.elemAt typingSource.remap 0);
  workLayers = withLeftModifiers [
    onboardMain
    (overlayRemaps (profileSelectors ++ leftNavigation) (builtins.elemAt typingSource.remap 1))
  ];
  gamingLayers = withLeftModifiers [
    onboardMain
    (
      profileSelectors
      ++ [
        (at 0 12 225) # Backlight down
        (at 0 13 224) # Backlight up
        (at 0 14 195) # Mute
        (at 0 15 197) # Volume down
        (at 0 16 196) # Volume up
        (at 1 15 193) # Previous track
        (at 1 16 192) # Next track
        (at 2 15 206) # Stop
        (at 2 16 194) # Play/pause
        (at 3 7 193)
        (at 3 8 194)
        (at 3 9 192)
        (at 4 0 100) # Left Shift
        (at 4 8 195)
        (at 4 9 197)
        (at 4 10 196)
        (at 4 14 104) # Right Shift
        (at 4 15 72) # Page Up
        (at 5 10 105) # Right Option
        (at 5 11 103) # Right Control
        (at 5 12 231) # Fn
        (at 5 14 71) # Home
        (at 5 15 75) # Page Down
        (at 5 16 74) # End
      ]
    )
  ];
  workFnColors = colorLayer (
    position: original:
    if position.index.colNr > 16 then
      black
    else if hasPosition profileSelectors position then
      color 255 166 68
    else
      paintNavigation position original
  ) fnColors;

  # Schema 15 uses 14-bit raw actuation values.
  workActuation = 8192;
  gamingActuation = 6144;
  modifierActuation = 10239;
  onboardGamepad = typingSource.gamepad // {
    profile = {
      angles = {
        fortniteStrafeAngle = false;
        joystickAngleAdjustment = 0;
        joystickShape = 0;
        snappyJoystick = false;
      };
      mainCurve = {
        point1 = {
          x = 0;
          y = 0;
        };
        point2 = {
          x = 85;
          y = 85;
        };
        point3 = {
          x = 170;
          y = 170;
        };
        point4 = {
          x = 255;
          y = 255;
        };
      };
    };
  };
  work = typingSource // {
    name = "Work";
    metadata = typingSource.metadata // {
      color = color 200 210 190;
    };
    analog = typingSource.analog // {
      actPoint = workActuation;
      rapidTriggerSensitivity = 614;
      rapidTriggerSecondarySensitivity = 819;
    };
    gamepad = onboardGamepad;
    customActuations = [
      (at 3 0 modifierActuation) # Caps Lock
      (at 4 0 modifierActuation) # Left Shift
      (at 4 14 modifierActuation) # Right Shift
      (at 5 0 modifierActuation)
      (at 5 1 modifierActuation)
      (at 5 2 modifierActuation)
      (at 5 6 modifierActuation) # Space
      (at 5 10 modifierActuation)
      (at 5 11 modifierActuation)
    ];
    remap = workLayers;
    rgb = rgb // {
      layers = [ workFnColors ];
    };
  };
  wasd = value: [
    (at 2 2 value) # W
    (at 3 1 value) # A
    (at 3 2 value) # S
    (at 3 3 value) # D
  ];
  gaming =
    name: profileColor:
    typingSource
    // {
      inherit name;
      metadata = typingSource.metadata // {
        color = profileColor;
      };
      analog = work.analog // {
        actPoint = gamingActuation;
      };
      gamepad = onboardGamepad;
      customActuations = [
        (at 3 0 modifierActuation)
        (at 5 1 14335)
        (at 5 6 workActuation)
      ];
      remap = gamingLayers;
      lightbar = {
        inheritGlobal = true;
        isEnabled = true;
        layers = [ ];
      };
      rgb = rgb // {
        brightness = 89;
        capsColor = color 255 171 0;
        fnLockColor = color 255 171 0;
        kbdArray = colorLayer (_: _: profileColor) rgb.kbdArray;
        layers = [ (colorLayer (_: _: black) fnColors) ];
      };
    };
  fpsBase = gaming "FPS" (color 0 170 220);
  fps = fpsBase // {
    # Wootility links this slot to the first onboard profile's remap.
    remap = null;
    analog = fpsBase.analog // {
      rapidTrigger = true;
      rapidTriggerSensitivity = 1229;
      rapidTriggerSecondarySensitivity = 1229;
      tachyonMode = true;
      tachyonModeFocus = 1;
      perKeyRapidTrigger = wasd true;
    };
    customActuations =
      fpsBase.customActuations
      ++ wasd 1638
      ++ [
        (at 4 0 4096)
        (at 5 0 3277)
      ];
  };
  drivingBase = gaming "Driving" (color 230 140 30);
  driving = drivingBase // {
    analog = drivingBase.analog // {
      actPoint = workActuation;
    };
    gamepad = drivingBase.gamepad // {
      mapping = drivingBase.gamepad.mapping // {
        gamepadMappingOverride = true;
        mappings = [
          (at 2 2 144) # W
          (at 3 1 135) # A
          (at 3 2 143) # S
          (at 3 3 136) # D
        ];
      };
    };
  };
  casualBase = gaming "Casual" (color 70 190 120);
  casual = casualBase // {
    customActuations = casualBase.customActuations ++ [
      (at 4 0 gamingActuation)
      (at 5 0 gamingActuation)
    ];
  };
in
{
  inherit typing macWork;
  # List order is the firmware slot order, with Work as the startup profile.
  onboard = [
    { profile = work; }
    {
      profile = fps;
      inheritsKeymap = work.name;
    }
    { profile = driving; }
    { profile = casual; }
  ];
}
