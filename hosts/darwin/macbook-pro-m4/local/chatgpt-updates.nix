{ pkgs, ... }: {
  # Nix owns deployment. This supported desktop policy is requirements TOML,
  # rather than the unrelated CLI check_for_update_on_startup preference.
  environment.etc."codex/requirements.toml".source =
    (pkgs.formats.toml { }).generate "codex-requirements.toml"
      { features.in_app_updates = false; };
}
