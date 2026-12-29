{
  self,
  lib,
  inputs,
  ...
}:
let
  systems = import ./supported-systems.nix;
  features = [
    {
      name = "Supervised SSH forwards";
      optionReference = {
        kind = "home";
        path = "services.sshForwards";
      };
      source = "modules/home/services/ssh-forwards.nix";
      platforms = systems;
      dependencies = "Home Manager; provisioned SSH authentication and host keys";
      state = "Forward processes; endpoints remain target-owned";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
    {
      name = "Protected Jujutsu identity";
      optionReference = {
        kind = "home";
        path = "programs.jujutsu.runtimeIdentity";
      };
      source = "modules/home/dev/jj-identity.nix";
      platforms = systems;
      dependencies = "Home Manager; runtime credential producer or enabled Git";
      state = "Private runtime identity fragment; signing policy remains independent";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
    {
      name = "Rust editor support";
      optionReference = {
        kind = "home";
        path = "programs.vscode.rust";
      };
      source = "modules/home/vscode/languages/rust.nix";
      platforms = systems;
      dependencies = "Home Manager; project-owned Cargo toolchain";
      state = "Editor configuration; remote editor installation paths remain target-owned";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
    {
      name = "Activation safety";
      optionReference = {
        kind = "nixos";
        path = "system.activationSafety";
      };
      source = "modules/nixos/system/activation-safety.nix";
      platforms = lib.filter (lib.hasSuffix "-linux") systems;
      dependencies = "NixOS native pre-switch checks; nvd";
      state = "No persistent application state; intentional hostname migrations are explicit";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
    {
      name = "Runtime IWD profiles";
      optionReference = {
        kind = "nixos";
        path = "networking.wireless.iwd.runtimeProfiles";
      };
      source = "modules/nixos/network/iwd-profiles.nix";
      platforms = lib.filter (lib.hasSuffix "-linux") systems;
      dependencies = "NixOS; protected root-owned runtime credential files";
      state = "Mutable IWD profiles; SSIDs and credentials remain outside the store";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
    {
      name = "Adaptive I/O cost";
      optionReference = {
        kind = "nixos";
        path = "hardware.ioCost";
      };
      source = "modules/nixos/hardware/iocost.nix";
      platforms = lib.filter (lib.hasSuffix "-linux") systems;
      dependencies = "NixOS; cgroup v2 I/O cost kernel support; selected whole disks";
      state = "Kernel controller state; measured operator policies take precedence";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
    {
      name = "Graphical practice VM";
      source = "flake/public-demo/graphical-vm.nix";
      platforms = [ "x86_64-linux" ];
      interface = "packages.x86_64-linux.public-demo-vm";
      dependencies = "QEMU; Sway software rendering; disposable local console";
      state = "Practice disk remains separate from the host account";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
    {
      name = "Validation and performance records";
      source = "scripts/workstation-evidence";
      platforms = systems;
      interface = "workstation-evidence CLI and validationManifest";
      dependencies = "Git; Nix for system validation; native host for platform-specific evidence";
      state = "Private local receipts and logs; reviewed summaries may be shared";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
    {
      name = "Git defaults";
      source = "modules/home/dev/git.nix";
      platforms = systems;
      interface = "Home Manager source-file import";
      dependencies = "Home Manager; libsecret on Linux or Keychain on macOS for credential storage";
      state = "Repositories and credential-backend data remain user-owned";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
    {
      name = "File search";
      source = "modules/home/shells/fzf.nix";
      platforms = systems;
      interface = "Home Manager source-file import";
      dependencies = "Home Manager; shell integration module for keybindings";
      state = "No application database; searched files remain user-owned";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
    {
      name = "Shell prompt";
      source = "modules/home/shells/starship.nix";
      platforms = systems;
      interface = "Home Manager source-file import";
      dependencies = "Home Manager; shell integration";
      state = "No persistent application state required";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
    {
      name = "Secure Boot preparation";
      optionReference = {
        kind = "nixos";
        path = "security.secureBootLanzaboote";
      };
      source = "modules/nixos/boot/secure-boot.nix";
      platforms = [ "x86_64-linux" ];
      interface = "security.secureBootLanzaboote options";
      dependencies = "UEFI; attended key enrollment and recovery";
      state = "Signing keys, ESP and recovery material require independent protection";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
    {
      name = "Application recovery drills";
      optionReference = {
        kind = "nixos";
        path = "services.applicationRecovery";
      };
      source = "modules/nixos/services/application-recovery/default.nix";
      platforms = [ "x86_64-linux" ];
      interface = "services.applicationRecovery.applications options";
      dependencies = "Provisioned backup repository; application-specific export and semantic checks";
      state = "Exports, backup repositories and drill receipts; live recovery remains operator-owned";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
    {
      name = "Service and backup health";
      source = "hosts/nixos/desktop/local/storage/health.nix";
      platforms = [ "x86_64-linux" ];
      interface = "hardware.storage.encryptedRoot.health options (desktop-local)";
      dependencies = "Desktop storage policy; operator-provided unattended notification command";
      state = "Freshness receipts and pending delivery state; notification acceptance is tested separately";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
    {
      name = "Windows guest";
      optionReference = {
        kind = "nixos";
        path = "virtualisation.libvirtWorkstation";
        moduleSource = "modules/nixos/virtualisation/libvirt/default.nix";
      };
      source = "modules/nixos/virtualisation/libvirt/.windows-vm/default.nix";
      platforms = [ "x86_64-linux" ];
      interface = "virtualisation.libvirtWorkstation.windowsVm options";
      dependencies = "libvirtWorkstation module; KVM; user-supplied Windows media";
      state = "Disk, firmware variables and virtual TPM must be recovered together";
      validation = "Static checks and module setting validation; runtime acceptance is operator-owned";
    }
  ];
  documentedFeatures = builtins.filter (feature: feature ? optionReference) features;
  # `modules/home/dev/git.nix` is exported as the selector `dev-git`.
  selector =
    source:
    lib.concatStringsSep "-" (
      lib.drop 2 (lib.splitString "/" (lib.removeSuffix ".nix" (lib.removeSuffix "/default.nix" source)))
    );
  optionReferences = map (
    feature:
    feature.optionReference
    // {
      module = selector (feature.optionReference.moduleSource or feature.source);
      path = lib.splitString "." feature.optionReference.path;
    }
  ) documentedFeatures;
  catalogSources = lib.unique (
    map (feature: feature.source) features
    ++ map (feature: feature.optionReference.moduleSource or feature.source) documentedFeatures
  );
  missingSources = builtins.filter (
    source: !builtins.pathExists (self.outPath + "/" + source)
  ) catalogSources;
  modulesFor =
    kind: exports:
    map (reference: exports.${reference.module}) (
      builtins.filter (reference: reference.kind == kind) optionReferences
    );
in
{
  flake.featureCatalog =
    assert lib.assertMsg (
      missingSources == [ ]
    ) "Feature catalog source paths do not exist: ${lib.concatStringsSep ", " missingSources}";
    {
      schema = 1;
      features = map (
        feature:
        removeAttrs feature [ "optionReference" ]
        // {
          interface = feature.interface or feature.optionReference.path;
        }
      ) features;
    };
  perSystem =
    { pkgs, ... }:
    let
      inherit (pkgs.stdenv.hostPlatform) system;
      # Evaluate what a consumer gets: exported modules and stock nixpkgs,
      # without this flake's special arguments or overlays.
      documented = {
        nixos = inputs.nixpkgs.lib.nixosSystem {
          inherit system;
          modules = modulesFor "nixos" self.nixosModules;
        };
        home = inputs.home-manager.lib.homeManagerConfiguration {
          pkgs = inputs.nixpkgs.legacyPackages.${system};
          modules = modulesFor "home" self.homeModules ++ [
            {
              home = {
                username = "reference";
                homeDirectory = "/tmp/reference";
                stateVersion = "26.05";
              };
            }
          ];
        };
      };
      options = lib.foldl' lib.recursiveUpdate { } (
        map (
          reference:
          lib.setAttrByPath reference.path (
            lib.getAttrFromPath reference.path documented.${reference.kind}.options
          )
        ) optionReferences
      );
      inherit
        (
          (pkgs.nixosOptionsDoc {
            inherit options;
            warningsAreErrors = true;
            transformOptions = option: option // { declarations = [ ]; };
          })
        )
        optionsJSON
        ;
    in
    {
      packages.feature-catalog = pkgs.writeText "feature-catalog.json" (
        builtins.toJSON self.featureCatalog
      );
      # What site/scripts/generate-content.ts turns into the reference pages.
      packages.docs-data = pkgs.linkFarm "nix-conf-docs-data" {
        "options.json" = "${optionsJSON}/share/doc/nixos/options.json";
        "features.json" = pkgs.writeText "features.json" (
          builtins.toJSON (
            lib.zipListsWith (feature: reference: {
              inherit (feature) name;
              inherit (feature.optionReference) path;
              inherit (reference) module;
            }) documentedFeatures optionReferences
          )
        );
        "modules.json" = pkgs.writeText "modules.json" (
          builtins.toJSON {
            home = builtins.attrNames self.homeModules;
            nixos = builtins.attrNames self.nixosModules;
            darwin = builtins.attrNames self.darwinModules;
          }
        );
      };
    };
}
