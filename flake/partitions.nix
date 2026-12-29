{ inputs, ... }: {
  imports = [ inputs.flake-parts.flakeModules.partitions ];

  partitionedAttrs = {
    apps = "dev";
    checks = "dev";
    libTests = "dev";
    devShells = "dev";
    formatter = "dev";
  };

  partitions.dev = {
    extraInputsFlake = ./dev;
    module = {
      imports = [ ./dev ];
      # The partition's own `inputs` replaces shared names such as nixpkgs with
      # its separate pins. Overrides are reviewed against these ones.
      _module.args.mainInputs = inputs;
    };
  };
}
