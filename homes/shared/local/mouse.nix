# The Pulsar X2 V2 Mini moves between both computers with the monitor's KVM, so
# they share one pointer speed. Acceleration is off on both. The same hand
# movement then covers the same number of logical pixels at any speed, and games
# that read the desktop pointer aim like games that read raw input.
#
# Both systems multiply mouse counts by one constant: libinput's flat profile by
# `1 + sensitivity`, macOS's linear mode by its tracking speed. macOS keeps the
# trackpad's speed and acceleration in separate settings, so nothing here
# affects it.
let
  # Stored in the mouse; changing it here does not program the mouse. DPI does
  # not change the polling rate, which this receiver caps at 1000 Hz. A higher
  # DPI only makes slow movements register sooner: at one inch per second the
  # first count takes 1.25 ms at 800, 0.63 ms at 1600 and 0.31 ms at 3200.
  deviceDpi = 1600;

  # The pointer speed to tune; raw-input games ignore it and see `deviceDpi`.
  # At 800 the pointer travels 8.6 times as far as the hand on the 93 DPI
  # logical desktop, which takes 8 cm to cross. Casiez et al. (2008) saw almost
  # no lifting of the mouse above 8 times and misses on 2 mm targets at 12
  # times, about 1100 here. Above 1066, one count also skips physical pixels at
  # the monitor's 1.5 scale. https://gwern.net/doc/design/2008-casiez.pdf
  desktopDpi = 800;
in
{
  inherit deviceDpi desktopDpi;
  speed = 1.0 * desktopDpi / deviceDpi;
}
