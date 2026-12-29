{
  # Bootstrap caches for commands using this flake, including the first build
  # before system settings are activated. Nix requires literal settings here;
  # this list applies to every output. Installed policy is feature-dependent
  # in modules/shared/cache.nix.
  nixConfig = {
    extra-substituters = [
      "https://nix-community.cachix.org"
      "https://cache.nixos-cuda.org"
      "https://nixos-raspberrypi.cachix.org"
    ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
      "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
    ];
  };

  inputs = {
    self.submodules = true;

    # Core
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    systems.url = "github:nix-systems/default";
    nixpkgs-personal = {
      url = "path:./pkgs";
      inputs = {
        flake-parts.follows = "flake-parts";
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
      };
    };
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    flake-schemas.url = "https://flakehub.com/f/DeterminateSystems/flake-schemas/0";
    nix-config-framework = {
      url = "path:./nix-config-framework";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        flake-schemas.follows = "flake-schemas";
        home-manager.follows = "home-manager";
        nix-darwin.follows = "nix-darwin";
      };
    };
    nix-seal = {
      url = "path:./nix-seal";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-homelab = {
      url = "path:./nix-homelab";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        nixpkgs-personal.follows = "nixpkgs-personal";
        flake-parts.follows = "flake-parts";
        git-hooks-nix.inputs.flake-compat.follows = "flake-compat";
      };
    };
    determinate = {
      url = "github:DeterminateSystems/determinate";
      inputs = {
        nix.inputs = {
          flake-parts.follows = "flake-parts";
          git-hooks-nix.inputs.flake-compat.follows = "flake-compat";
        };
      };
    };

    # Package Libraries
    nix4vscode = {
      url = "github:nix-community/nix4vscode";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
      };
    };
    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Tools
    stylix = {
      url = "github:nix-community/stylix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
        flake-parts.follows = "flake-parts";
      };
    };
    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
      };
    };
    nvf = {
      url = "github:NotAShelf/nvf";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-compat.follows = "flake-compat";
      };
    };

    # NixOS Hardware
    # Keep the Pi kernel and firmware on the vendor's tested, cached pin.
    # The Pi NixOS system itself uses the root nixpkgs input, like desktop.
    nixos-raspberrypi.url = "github:nvmd/nixos-raspberrypi/main";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lanzaboote = {
      # This pinned upstream revision retains the booted generation and the
      # previous bootloader measurement during an update. Both repairs are
      # newer than v1.2.0; use a revision that includes both repairs.
      url = "github:nix-community/lanzaboote/69c7f74b872aae4f360bdd0050106e0fddfed7aa";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.pre-commit.inputs.flake-compat.follows = "flake-compat";
    };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake/beta";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
      };
    };
    helium-browser = {
      url = "github:0xc000022070/helium-browser-flake";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
      };
    };

    # Dependency Override
    flake-compat = {
      url = "github:NixOS/flake-compat";
      flake = false;
    };

    # Pinned DNS blocking data. Updating this input is an explicit policy
    # review captured in flake.lock, not an unreviewed runtime list download.
    stevenblack-hosts = {
      url = "github:StevenBlack/hosts";
      flake = false;
    };
  };

  outputs =
    inputs:
    let
      myLib = import ./lib { inherit (inputs.nixpkgs) lib; };
    in
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      systems = import ./flake/supported-systems.nix;
      imports = [
        ./flake/build-platform.nix
        ./flake/targets.nix
        ./flake/exports.nix
        ./flake/partitions.nix
        ./flake/runtime.nix
        ./flake/public-guide.nix
        ./hosts/shared/local/flake/validation.nix
        ./flake/feature-catalog.nix
        ./flake/documentation.nix
        ./flake/overrides.nix
        ./flake/lint-checks.nix
        ./hosts/shared/local/flake/raspberry-pi.nix
        ./hosts/shared/local/flake/desktop.nix
        ./hosts/shared/local/flake/macbook.nix
        ./hosts/shared/local/flake/desktop-installer.nix
        ./flake/schemas.nix
      ];

      _module.args.myLib = myLib;

      perSystem = { system, ... }: {
        _module.args.myLib = myLib;
        packages = inputs.nixpkgs-personal.packages.${system} // {
          nix-seal = inputs.nix-seal.packages.${system}.default;
        };
      };
    };
}
