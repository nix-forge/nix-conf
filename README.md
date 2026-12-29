# nix-conf

[![Take one module. Leave the rest.](.github/assets/banner.svg)](https://nix-forge.github.io/nix-conf/)

[Use a module](https://nix-forge.github.io/nix-conf/docs/use-a-module/) ·
[Modules](https://nix-forge.github.io/nix-conf/docs/modules/) ·
[The desktop](https://nix-forge.github.io/nix-conf/docs/desktop/) ·
[Ideas to borrow](https://nix-forge.github.io/nix-conf/docs/ideas/)

This is the configuration of a NixOS desktop, a MacBook and a Raspberry Pi, all
in daily use. Its modules also work one at a time in your flake: no fork, no
overlay, no `specialArgs`.

![The NixOS desktop: Hyprland with a customized Noctalia shell](site/public/shots/desktop.webp)

## Use one module

Add the input. Keep `git+https`, because `github:` leaves out the submodules.

```nix
inputs.nix-conf.url = "git+https://github.com/nix-forge/nix-conf";
```

Add `nix-conf` to the arguments of `outputs`, and import a module next to your own:

```nix
modules = [
  nix-conf.homeModules.dev-git
  { programs.git.settings.user.name = "Alice"; }
];
```

[Use a module](https://nix-forge.github.io/nix-conf/docs/use-a-module/) has the
same steps for NixOS and macOS.

## Good ones to start with

| Module | What you get |
| --- | --- |
| [`dev-git`](modules/home/dev/git.nix) | Readable diffs, rebase by default, credentials in the system keyring |
| [`shells-starship`](modules/home/shells/starship.nix) | A prompt with Git state, exit codes and slow commands |
| [`desktop-dictation`](modules/home/desktop/dictation.nix) | Speech to text in any app, with a model on your machine |
| [`security-pam`](modules/darwin/security/pam.nix) | Touch ID for `sudo` on macOS |
| [`system-activation-safety`](modules/nixos/system/activation-safety.nix) | NixOS rebuilds that refuse another machine's configuration |
| [`network-scoped-ingress`](modules/nixos/network/scoped-ingress.nix) | NixOS ports that open only to the networks you list |

[All modules](https://nix-forge.github.io/nix-conf/docs/reference/all-modules/)
lists the rest.

## What it is not

It is not a distribution or an installer. The files in `hosts/` and `homes/`
describe specific hardware. Read them as examples, and do not activate them.

## More from nix-forge

- [Wyrmhole](https://github.com/nix-forge/wyrmhole) sends chosen
  services through WireGuard, and stops them if it drops.
- [nix-seal](https://github.com/nix-forge/nix-seal) keeps post-quantum secrets
  in Git.
- [nix-homelab](https://github.com/nix-forge/nix-homelab) has modules for
  self-hosted media and home services.
- [nix-config-framework](https://github.com/nix-forge/nix-config-framework)
  finds hosts, homes and modules by file location.

## Contributing

[CONTRIBUTING.md](CONTRIBUTING.md) explains the layout and the checks.
[SUPPORT.md](SUPPORT.md) says where to ask, and [SECURITY.md](SECURITY.md) how
to report a vulnerability. If a module or an idea ends up in your configuration,
a star helps other people find it.

[MIT](LICENSE) licensed.

[![OpenSSF Baseline](https://www.bestpractices.dev/projects/14637/baseline)](https://www.bestpractices.dev/en/projects/14637/baseline-2)
[![OpenSSF Best Practices](https://www.bestpractices.dev/projects/14637/badge)](https://www.bestpractices.dev/en/projects/14637/passing)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/nix-forge/nix-conf/badge)](https://scorecard.dev/viewer/?uri=github.com/nix-forge/nix-conf)
