# The interactive desktop modules, all inert until enabled. The optional emoji
# font shim acts on import and needs the fonts module, so select it by name.
{
  imports = [
    ./applications.nix
    ./bar.nix
    ./capture.nix
    ./clipboard.nix
    ./core.nix
    ./dictation.nix
    ./hdr.nix
    ./idle.nix
    ./launcher.nix
    ./lock-screen.nix
    ./monitor-kvm.nix
    ./night-light.nix
    ./noctalia.nix
    ./notifications.nix
    ./walker.nix
    ./wallpaper
    ./workflow.nix
  ];
}
