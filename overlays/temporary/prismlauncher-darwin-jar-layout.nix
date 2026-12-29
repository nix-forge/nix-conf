_: {
  reason = "The app keeps its JARs in the executable directory, where codesign expects code.";
  upstream = "https://github.com/PrismLauncher/PrismLauncher/blob/12.0.0/CMakeLists.txt";
  removal = "The selected recipe or upstream installs the JARs in the bundle's resources directory.";
  reviewedSources = {
    "pkgs/by-name/pr/prismlauncher-unwrapped" =
      "738914d7e3c6d7c91982a82d9029adf1524c15bbbb6f8cf9adc9098fdda9956e";
    "pkgs/by-name/pr/prismlauncher" =
      "79f325a15255ce209f5afbfeae57b485a0998571d6e0086bb3f75ea7bce74e61";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      buildCommand = old.buildCommand + ''
        contents="$out/Applications/PrismLauncher.app/Contents"
        mv "$contents/MacOS/jars" "$contents/Resources/jars"
        ln -s ../Resources/jars "$contents/MacOS/jars"
      '';
    });
}
