# Wooting 80HE

The desktop's Wooting module generates the firmware profiles, device settings,
layout reference, and profile tools. It also configures seat-scoped input access
and contributes the reviewed USBGuard rules for the keyboard's normal and
restore modes.

Edit `.profiles.nix` for the profile settings and `.device.nix` for global
device settings. The Typing export supplies the shared white palette and the
base layout used to generate the other profiles.

## Build the setup

```sh
nix build --no-write-lock-file --out-link result-wooting \
  .#nixosConfigurations.desktop.config.system.build.wootingProfiles
```

Desktop activation installs the same bundle at `/etc/wooting/profiles`.

<!-- These links target the generated files shipped beside this guide. -->
<!-- rumdl-disable MD057 -->
[setup.json](setup.json) lists the firmware slot order and device-wide settings.

| Slot | Profile | Purpose |
| --- | --- | --- |
| 1 | [Work](onboard/1-work.json) | White backlight, work navigation, and profile selectors |
| 2 | [FPS](onboard/2-fps.json) | WASD actuation and Rapid Trigger, with the Work keymap |
| 3 | [Driving](onboard/3-driving.json) | WASD gamepad controls and an amber palette |
| 4 | [Casual](onboard/4-casual.json) | Casual gaming actuation and a green palette |

[Typing](01-typing.json) and [Mac Work](02-mac-work.json) are alternate profiles
for typing. Open the [Work layout](onboard/layout.html) or the
[Mac Work layout](layout.html) to inspect the main and Fn layers.
On every profile, the three switches immediately left of Space are
**Control → Option/Alt → Command/Super**. Use the same firmware settings on
macOS and Linux with the default operating-system modifier assignments.
<!-- rumdl-enable MD057 -->

Work, Typing, and Mac Work share the approved main backlight of RGB
**228/255/228** at **20%**. Caps Lock is lavender (**210/180/255**) when on.
The light bar stays dark when Caps Lock is off and lights its final three LEDs
at **220/255/220** when on. The firmware can round the stored RGB channels.
Fn colors identify navigation, brightness, and media keys. Work also highlights
its four Fn+number profile selectors in amber.

## Restore or update the keyboard

Wootility 5.4.2 imports profiles by share code. Use the generated bundle as the
source for each code. Build and validation are local. Publishing a profile
deliberately uploads that profile to Wooting's sharing service.

```sh
cd result-wooting
./bin/wooting-profile-share validate --profile onboard/1-work.json
./bin/wooting-profile-share publish --profile onboard/1-work.json
```

Run `publish` for each profile you need. In Wootility, duplicate the existing
profiles into the inactive library for recovery, then import each code using
**My Profiles → Import Profile**. Place the profiles in the order shown above.
Work goes first so it loads at startup and supplies the inherited FPS keymap.
Choose **Save to Keyboard** to write the firmware settings.
[Wooting's startup and slot-order guide](https://help.wooting.io/article/104-how-to-change-default-profile-at-startup)

Use **Keyboard Settings** to apply the device-wide values in `setup.json`.
Use the global **Light Indicator** settings for the profile-color layer
inherited by the gaming profiles. This setup uses ANSI, NKRO, 8000 Hz polling,
and Xbox controller mode for Driving on Linux. RGB dims after five minutes and
turns off after ten. Wootility controls these separately from profile imports.
[Wooting's controller-mode guide](https://help.wooting.io/article/100-how-to-change-your-keyboard-gamepad-mode)

The tool reads a published profile back from Wooting before reporting its code.
It can reuse or verify a previously published code. To check an imported
profile, compare a native re-export locally, or re-share it in Wootility and
compare the resulting code.

```sh
./bin/wooting-profile-share compare-import --profile onboard/1-work.json \
  --imported reexport.json
./bin/wooting-profile-share compare-import --profile onboard/1-work.json \
  --code CODE_FROM_WOOTILITY
```

The comparison checks profile content. Confirm firmware persistence by
reconnecting the keyboard and checking the slot order, the three modifiers
on both layers, and Work's Caps Lock key and light bar.

The share tool validates the reviewed schema 15 ANSI 80HE settings, including
indexed actuation values, the selected Rapid Trigger and driving settings, and
the solid Caps Lock light bar. It rejects unsupported fields. Private release
records under the user state directory keep the verified code and profile
digest. After an interrupted upload, use `verify` to recover a known code.
Use `publish --republish` only when intentionally creating another publication.

The legacy `wooting-mac-work` command still selects the Mac Work alternate
profile. System builds generate files and device access rules. Run **Save to
Keyboard** in Wootility to change onboard memory.
