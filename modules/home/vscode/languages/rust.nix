{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.vscode.rust;
in
{
  key = "nix-conf/vscode/rust/homeManager";
  imports = [
    ../default.nix
    ../base/native-debugger.nix
  ];
  options.programs.vscode.rust = {
    analyzerPackage = lib.mkOption {
      type = lib.types.package;
      default = pkgs.rust-analyzer;
      description = "Rust analyzer used by the editor. Cargo and toolchains remain owned by each project.";
    };
    allTargets = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Analyze and check all Cargo targets.";
    };
    denyWarnings = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Treat Clippy warnings as errors in editor checks.";
    };
  };
  config.programs.vscode.catalogExtensionIds = [ "rust-lang.rust-analyzer" ];
  config.programs.vscode.profiles.default = {
    userSettings = {
      "[rust]" = {
        "editor.defaultFormatter" = lib.mkDefault "rust-lang.rust-analyzer";
        "editor.formatOnSave" = lib.mkDefault false;
      };
      "rust-analyzer.server.path" = lib.mkDefault (lib.getExe cfg.analyzerPackage);
      # Bound concurrent analysis and compiler work at open/save. Interactive
      # analyzer workers and Cargo commands run from the terminal keep their defaults.
      "rust-analyzer.cachePriming.numThreads" = lib.mkDefault 4;
      "rust-analyzer.check.extraEnv".CARGO_BUILD_JOBS = lib.mkDefault "4";
      # Keep the strict Clippy profile for hosts that request it. Ordinary
      # on-save checks can skip Clippy's additional analysis.
      "rust-analyzer.check.command" = lib.mkDefault (if cfg.denyWarnings then "clippy" else "check");
      "rust-analyzer.check.allTargets" = lib.mkDefault cfg.allTargets;
      "rust-analyzer.check.extraArgs" = lib.mkDefault (
        lib.optionals cfg.denyWarnings [
          "--"
          "-D"
          "warnings"
        ]
      );
      "rust-analyzer.cargo.allTargets" = lib.mkDefault cfg.allTargets;
      "rust-analyzer.debug.engine" = "llvm-vs-code-extensions.lldb-dap";
    };
  };
}
