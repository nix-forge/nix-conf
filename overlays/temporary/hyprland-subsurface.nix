_: {
  reason = "Mapped subsurface size can dereference a disposed surface resource.";
  upstream = "https://github.com/hyprwm/Hyprland";
  removal = "The unmodified size accessor handles disposed resources and passes mapped parent-first teardown, damage and shutdown checks.";
  evidence = [
    "https://github.com/nix-forge/nix-conf/actions/runs/38322581431/job/115055022924"
    "https://github.com/nix-forge/nix-conf/actions/runs/41226706466/job/124612259173"
  ];
  reviewedSources = {
    "pkgs/by-name/hy/hyprland" = "252677dc240ac29c36c9e50791b13579bb8be1628981aa29b03c1840143c7e41";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      # Keep unrelated repository edits out of the native package source hash.
      patches = (old.patches or [ ]) ++ [
        (builtins.path {
          path = ./patches/hyprland-subsurface-parent-lifetime.patch;
          name = "hyprland-subsurface-parent-lifetime.patch";
        })
      ];
    });
}
