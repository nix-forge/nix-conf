_: {
  reason = "HyprGlass hooks the compositor's renderer ABI, so the plugin loads only into the Hyprland release it was built for. Other releases use native blur.";
  upstream = "https://github.com/hyprnux/hyprglass/releases";
  removal = "The desktop no longer uses HyprGlass. For a new Hyprland, update the plugin in nixpkgs-personal, then this version.";
  inputPath = [ "nixpkgs" ];
  packageName = "hyprland";
  supportedVersion = "0.57.2";
}
