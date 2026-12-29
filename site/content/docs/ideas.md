---
title: Ideas to borrow
description: Four solutions that you can rebuild in any Nix configuration.
---

## Workarounds that expire

Every configuration collects patches, and nobody remembers which are still needed. Here,
each one is a record that says why it exists and what would make it unnecessary:

```nix title="overlays/temporary/microsocks-credential-files.nix (shortened)"
{
  reason = "MicroSocks accepts authentication only through argv, exposing decrypted credentials.";
  upstream = "https://github.com/rofl0r/microsocks/blob/v1.0.5/sockssrv.c";
  removal = "Upstream supports private username/password files.";
  inputPath = [ "nixpkgs" ];
  reviewedSources."pkgs/by-name/mi/microsocks" = "58915c5f…";
  apply = package: package.overrideAttrs (old: { /* the patch */ });
}
```

`reviewedSources` is the trick. When an update changes those upstream files, evaluation
fails until somebody has looked at the patch again. `just overrides` lists every record.

[Read how it works](https://github.com/nix-forge/nix-conf/blob/main/overlays/README.md)

## Rebuilds that know their machine

With several machines in one flake, `switch --flake .#laptop` on the desktop is one typo
away. A check that runs before activation compares the host names and stops
on the wrong machine. On the right one, it prints what the rebuild changes:

```text
refusing to activate 'laptop' on host 'desktop'
```

[Read the module](https://github.com/nix-forge/nix-conf/blob/main/modules/nixos/system/activation-safety.nix),
or import it as `nixosModules.system-activation-safety`.

## Ports open to a network

`allowedTCPPorts` opens a port to everyone who can reach the machine. Here, a port comes
with its sources:

```nix
networking.nftables.enable = true;
networking.firewall.sourceScopedRules.jellyfin = {
  sources = [ "192.168.1.0/24" ];
  tcpPorts = [ 8096 ];
};
```

If another module opens the same port to everyone, the list would be meaningless. So the
build fails and names the rule.

[Read the module](https://github.com/nix-forge/nix-conf/blob/main/modules/nixos/network/scoped-ingress.nix),
or import it as `nixosModules.network-scoped-ingress`.

## Modules that bring what they need

Modules in a personal flake usually expect `inputs`, helper functions or an overlay from
that flake, so nobody else can import them. Here, exporting a module fills those
arguments in. It also adds the packages that your nixpkgs lacks, without changing your
package set.

[Read the arguments](https://github.com/nix-forge/nix-conf/blob/main/flake/exports.nix) and
[the function that binds them](https://github.com/nix-forge/nix-config-framework/blob/main/lib/default.nix).
