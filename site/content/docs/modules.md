---
title: Modules
description: The modules worth starting with, what they do and what they need.
---

The names below are flake outputs: `dev-git` for Home Manager is
`nix-conf.homeModules.dev-git`. [Use a module](./use-a-module.mdx) shows the
whole setup.

## Home Manager

These work on Linux and macOS unless the text says otherwise.

| Module | What you get | What to set |
| --- | --- | --- |
| `dev-git` | Git with delta, histogram diffs, rebase by default and stored credentials | Nothing |
| `shells-starship` | A quiet prompt with Git state, exit codes and slow commands. Uses a Nerd Font | Nothing |
| `shells-fzf` | File and history search with good defaults | Nothing |
| `desktop-dictation` | Speech to text in any app, with a model on your machine | `programs.voiceDictation.enable` |
| `keyboard-macos-shortcuts` | Command-key shortcuts in every desktop app on Hyprland, with exceptions for terminals, games and virtual machines | `keyboard.macosShortcuts.enable` and `.deviceNames` |
| `desktop` | Parts for a Hyprland desktop: bar, launcher, clipboard, capture, idle. Linux | `desktop.enable`, with Hyprland enabled in Home Manager |
| `services-ssh-forwards` | SSH port forwards that a service keeps alive | `services.sshForwards` |
| `dev-git-privacy` | Stops a commit or push that contains a private email address | `programs.git.emailPrivacy.enable` and `.policyFile` |

## NixOS

| Module | What you get | What to set |
| --- | --- | --- |
| `system-activation-safety` | A package diff, and no activation on the wrong machine | `system.activationSafety.enable` |
| `network-scoped-ingress` | Ports that are open only to the networks you list | `networking.firewall.sourceScopedRules`, with nftables enabled |
| `services-ssh-post-quantum` | A second SSH server that accepts only ML-DSA-87 keys | `services.sshPostQuantum`: `enable`, `port` and `authorizedKeys` |
| `services-nginx-post-quantum` | Post-quantum key exchange for nginx, and ECDSA certificates from ACME | Nothing |
| `hardware-iocost` | Fair disk sharing between services | `hardware.ioCost.enable` and `.kernelDevicePatterns` |
| `hardware-zram` | Compressed swap in memory | Nothing |
| `boot-secure-boot` | Secure Boot with Lanzaboote. You create and enroll the keys yourself | `security.secureBootLanzaboote.enable` and `.pkiBundle` |
| `services-application-recovery` | A frame for application backups and restore drills. You write the commands | `services.applicationRecovery.applications` |

## macOS

| Module | What you get | What to set |
| --- | --- | --- |
| `security-pam` | Touch ID for `sudo` | Nothing |
| `security-firewall` | The application firewall in stealth mode | Nothing |

[All modules](/docs/reference/all-modules) lists the rest, and
[Options](/docs/reference/options) has the details of the larger ones.

## What was checked

In December 2026, each of the 402 module outputs was evaluated alone in an empty
configuration, with an unmodified nixpkgs:

- **356** evaluate as they are.
- **40** install unfree software and need `allowUnfree`. Examples are `fonts`, `gaming`,
  `chrome` and most `vscode` modules.
- **6** need something else. `desktop-lock-screen` needs `desktop-idle`, `macos` needs the
  home directory of your user, and the `server` modules need the Minecraft license accepted.
  For `desktop-envs` and `display-managers`, choose one of the modules inside.

Evaluation shows that a module fits into a configuration. Only the modules used by the
three machines are also known to run, on that hardware.
