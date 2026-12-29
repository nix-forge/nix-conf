# Compatibility entry point. Package installation and caching are owned by the
# shared font module; Home Manager removes the old managed XDG links on switch.
{ options, ... }: {
  config =
    if options ? typography then
      { typography.optionalEmoji.enable = true; }
    else
      { warnings = [ "desktop-optional-emoji-fonts has no effect without the fonts module." ]; };
}
