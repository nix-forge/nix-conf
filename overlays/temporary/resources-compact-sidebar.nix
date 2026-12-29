_: {
  reason = "The compact sidebar and the graph palette are a source patch for one Resources release, which also needs an upstream fix to group processes by application on NixOS. Other releases use the stock monitor.";
  upstream = "https://gitlab.gnome.org/GNOME/Incubator/resources/-/merge_requests/719";
  removal = "The desktop no longer uses this sidebar. For a new Resources, drop the merged grouping fix and port the patch in nixpkgs-personal, then update this version.";
  inputPath = [ "nixpkgs" ];
  packageName = "resources";
  supportedVersion = "51.0";
}
