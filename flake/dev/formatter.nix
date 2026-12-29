{
  inputs,
  lib,
  mainInputs,
  ...
}:
{
  imports = [ inputs.treefmt-nix.flakeModule ];
  perSystem = { myLib, pkgs, ... }: {
    treefmt = {
      settings.global.excludes = map (path: "${path}/**") (import ./.submodules.nix) ++ [
        "**/*.age"
        "**/*.cms"
        # nix-seal signs these exact bytes; reformatting breaks the signature.
        "secrets/*/seal.json"
      ];
      # Keep path-flake checks hermetic in linked worktrees.  treefmt creates a
      # fresh Git repository for its diff check and must not inherit the
      # worktree's external `.git` pointer.
      projectRoot = lib.mkForce (lib.cleanSource inputs.self.outPath);
      programs = {
        # YAML and GitHub Actions
        yamlfmt = {
          settings.formatter.max_line_length = 100;
          enable = true;
          priority = 100;
        };
        actionlint = {
          enable = true;
          priority = 200;
        };
        yamllint = {
          enable = true;
          priority = 300;
          settings = {
            extends = "default";
            rules = {
              # Repository YAML uses one document per file.
              document-start = "disable";
              # yamlfmt emits one space before inline comments.
              comments.min-spaces-from-content = 1;
              # GitHub Actions uses the YAML 1.2 key `on`.
              truthy.check-keys = false;
              line-length = {
                max = 160;
                level = "error";
              };
            };
          };
        };

        # Nix
        deadnix = {
          enable = true;
          priority = 100;
        };
        statix = {
          enable = true;
          priority = 200;
        };
        nixfmt = {
          enable = true;
          width = 100;
          strict = true;
          priority = 300;
        };
        nixf-diagnose = {
          package = pkgs.buildPackages.nixf-diagnose.override {
            # Take the repaired library from the Nixpkgs pin it is reviewed against.
            nixf =
              let
                mainPkgs = mainInputs.nixpkgs.legacyPackages.${pkgs.stdenv.buildPlatform.system};
              in
              (import ../../overlays/temporary {
                inputs = mainInputs;
                pkgs = mainPkgs;
              }).apply
                "nixd-release"
                mainPkgs.nixf;
          };
          enable = true;
          autoFix = false;
          priority = 400;
        };

        # Shell
        shfmt = {
          enable = true;
          indent_size = 2;
          simplify = true;
          priority = 100;
        };
        shellcheck = {
          enable = true;
          priority = 200;
        };

        # Lua
        stylua = {
          enable = true;
          settings = {
            column_width = 100;
            indent_type = "Spaces";
            indent_width = 2;
            line_endings = "Unix";
            quote_style = "AutoPreferDouble";
          };
        };

        # Other
        keep-sorted.enable = true;
        just.enable = true;
        taplo.enable = true;
        rustfmt.enable = true;
        rumdl-check.enable = true;
        typos = {
          enable = true;
          configFile = ".config/typos.toml";
        };
        prettier = {
          enable = true;
          excludes = [
            "*.md"
            "*.yaml"
            "*.yml"
          ];
          settings.proseWrap = "always";
        };
        stylua.includes = [ ".config/luacheckrc" ];
      };
      settings.formatter = {
        nix-template = {
          command = "${
            myLib.writers.writeShellApplication { pkgs = pkgs.buildPackages; } {
              name = "format-nix-template";
              runtimeInputs = [
                pkgs.buildPackages.nixfmt
                pkgs.buildPackages.coreutils
              ];
              text = ''
                # shellcheck shell=bash
                # nixfmt formats stdin without restricting the source filename's extension.
                set -euo pipefail
                temporary=$(mktemp)
                trap 'rm -f "$temporary"' EXIT
                for source in "$@"; do
                  # --filename labels stdin; output goes to a distinct temporary file.
                  # shellcheck disable=SC2094
                  nixfmt --strict --width 100 --filename "$source" <"$source" >"$temporary"
                  cat "$temporary" >"$source"
                done
              '';
            }
          }/bin/format-nix-template";
          includes = [ "*.nix.in" ];
        };
        swift-format = {
          command = "${pkgs.buildPackages.swift-format}/bin/swift-format";
          options = [
            "format"
            "--in-place"
            "--configuration"
            "modules/.swift-format"
          ];
          includes = [ "*.swift" ];
        };
        # Spelling suggestions require review, especially for protocol names.
        typos.options = lib.mkForce [
          "--force-exclude"
          "--config"
          ".config/typos.toml"
        ];
      };
    };
  };
}
