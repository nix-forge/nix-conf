_: {
  reason = "The shell's compact controls are source patches for one Noctalia release. The desktop refuses to evaluate with another one.";
  upstream = "https://github.com/noctalia-dev/noctalia/releases";
  removal = "The desktop uses the stock shell. For a new Noctalia, port the patches in nixpkgs-personal, then update this version.";
  inputPath = [ "nixpkgs" ];
  packageName = "noctalia";
  supportedVersion = "5.8.0";
}
