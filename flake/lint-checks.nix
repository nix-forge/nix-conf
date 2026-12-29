{ self, ... }: {
  # The required Linux lint job owns portable tooling. Native jobs own the
  # remaining checks; additions within either tool configuration follow it.
  # Rust package and quality checks retain their native platform selection.
  flake.lintChecks = builtins.mapAttrs (_: checks: {
    inherit (checks)
      pre-commit
      runtime-source-policy
      stylesheet-quality
      swift-quality
      lua-quality
      treefmt
      ;
  }

  ) self.checks;
  # Hosted CI runs these checks before native work. Keep the complete lintChecks
  # inventory for local consumers and native-check exclusions. The lint job
  # runs the same generated all-file hooks in devShells.ci, plus publication
  # history scanning; rebuilding a check whose hook runs the same tool over the
  # same tracked files adds no scope. Return a name to the hosted set when its
  # hook is removed or stops covering every file the check reads.
  flake.hostedLintChecks = builtins.mapAttrs (
    _: checks:
    removeAttrs checks [
      "pre-commit"
      "treefmt"
      "stylesheet-quality"
      "swift-quality"
      "lua-quality"
    ]
  ) self.lintChecks;

  flake.ciChecks = builtins.mapAttrs (
    system: checks: removeAttrs checks (builtins.attrNames (self.lintChecks.${system} or { }))
  ) self.checks;
}
