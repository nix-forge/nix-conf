_: {
  reason = "The compact sidebar is a source patch for one Nautilus release. Other releases use the stock file manager.";
  upstream = "https://gitlab.gnome.org/GNOME/nautilus/-/tags";
  removal = "The desktop no longer uses the compact sidebar. For a new Nautilus, port the patch in nixpkgs-personal, then update this version.";
  inputPath = [ "nixpkgs" ];
  packageName = "nautilus";
  supportedVersion = "51.1";
}
