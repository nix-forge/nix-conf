---
title: How it fits together
description: How hosts, homes and modules become three working systems.
---

```text
hosts/nixos/desktop/          one machine
├── default.nix               the modules it uses
└── local/                    settings that only fit this machine
homes/desktop/                one user environment, same structure
modules/
├── nixos/  darwin/  home/    features that any machine can select
└── shared/                   features for more than one of them
overlays/                     package choices and temporary patches
```

A host lists features by name:

```nix title="hosts/nixos/desktop/default.nix (shortened)"
{ modules, ... }:
{
  system = "x86_64-linux";
  modules = with modules; [
    system-activation-safety
    network-scoped-ingress
    desktop-envs-hyprland
  ];
  homes.alice.config = "alice@desktop";
}
```

There are no import paths to maintain.
[nix-config-framework](https://nix-forge.github.io/nix-config-framework/) finds the hosts,
homes and modules, and names each module after its place in the tree:
`modules/nixos/network/scoped-ingress.nix` is `network-scoped-ingress`. The same names are
the flake outputs that you import.

## Three rules

1. **A feature or a preference?** What another machine could use goes to `modules/`. What fits
   only one goes to its `local/`.
2. **One owner for each setting.** If two machines need different values, the feature gets an
   option.
3. **Selecting is enabling.** A module acts when a machine selects it. Some also wait for an
   `enable` option, such as optional services.

## Four parts are separate repositories

They are Git submodules with their own checks and documentation: `pkgs/`
([nixpkgs-personal](https://nix-forge.github.io/nixpkgs-personal/)),
`nix-config-framework/`, `nix-seal/` and `nix-homelab/`. Clone with:

```bash
git clone --recurse-submodules https://github.com/nix-forge/nix-conf
```

## Build your own like this

Do not fork this repository: most of it describes machines that you do not have. Start with
the [framework's guide](https://nix-forge.github.io/nix-config-framework/getting-started/),
and import modules from here as you need them.

To change something here instead, read
[CONTRIBUTING.md](https://github.com/nix-forge/nix-conf/blob/main/CONTRIBUTING.md).
