_: {
  reason = "Semgrep 1.180.0 pins tomli to 2.4, while nixpkgs provides 2.5.0, so the package and every development shell that contains it fail to build.";
  upstream = "https://github.com/NixOS/nixpkgs/pull/607363";
  removal = "The nixpkgs input contains the linked change, which relaxes the tomli pin.";
  reviewedSources."pkgs/development/python-modules/semgrep" =
    "7a2ee4354d3fae50a7b4005feca90e6d01b61d99a7d031c04849c6a0dd08e31a";
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overridePythonAttrs (old: {
      pythonRelaxDeps = old.pythonRelaxDeps ++ [ "tomli" ];
    });
}
