_: {
  reason = "Taplo 0.10.0 rejects the current SchemaStore catalog identifier, disabling automatic TOML schema associations.";
  upstream = "https://github.com/tamasfe/taplo/issues/799";
  removal = "The unmodified Taplo release loads the current SchemaStore catalog and retains support for the legacy identifier.";
  reviewedSources = {
    "pkgs/by-name/ta/taplo" = "f1badeecfdad4c5e1f1d1b31073e2770c8d68ed92f3812df997ecb7d7429056e";
  };
  inputPath = [ "nixpkgs" ];
  affectedVersions = {
    from = "0.10.0";
    until = "0.10.1";
  };
  apply =
    package:
    package.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace crates/taplo-common/src/schema/associations.rs \
          --replace-fail '"https://json.schemastore.org/schema-catalog.json";' \
            '"https://www.schemastore.org/schema-catalog.json";' \
          --replace-fail 'if s != SCHEMA_STORE_CATALOG_SCHEMA_URL {' \
            'if !matches!(s.as_ref(), SCHEMA_STORE_CATALOG_SCHEMA_URL | "https://json.schemastore.org/schema-catalog.json" | "https://raw.githubusercontent.com/SchemaStore/schemastore/master/src/schemas/json/schema-catalog.json") {'
      '';
    });
}
