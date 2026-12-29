_: {
  reason = "The view switcher, date controls and month and week views are a source patch for one GNOME Calendar release. Other releases use the stock calendar.";
  upstream = "https://gitlab.gnome.org/GNOME/gnome-calendar/-/tags";
  removal = "The desktop no longer uses this layout. For a new GNOME Calendar, port the patch in nixpkgs-personal, then update this version.";
  inputPath = [ "nixpkgs" ];
  packageName = "gnome-calendar";
  supportedVersion = "51.0";
}
