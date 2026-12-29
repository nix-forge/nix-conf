{ inputs, ... }:
let
  attrsetSchema =
    {
      doc,
      what,
      childWhat,
    }:
    {
      version = 1;
      inherit doc;
      inventory = output: {
        inherit what;
        evalChecks.isAttributeSet = builtins.isAttrs output;
        children = builtins.mapAttrs (_: value: {
          what = childWhat;
          evalChecks.isAttributeSet = builtins.isAttrs value;
        }) output;
      };
    };
in
{
  flake.schemas = inputs.flake-schemas.exportedSchemas // {
    featureCatalog = {
      version = 1;
      doc = "Bounded reusable feature inventory and support requirements; observed validation is recorded separately.";
      inventory = output: {
        what = "feature inventory";
        evalChecks.valid = output.schema == 1 && builtins.isList output.features;
      };
    };
    validationManifest = {
      version = 1;
      doc = "Required native build, activation, runtime and recovery evidence; this inventory is not a pass record.";
      inventory = output: {
        what = "validation requirements";
        evalChecks.valid = output.schema == 1 && builtins.isList output.checks;
      };
    };
    overrides = {
      version = 1;
      doc = "Registered deviations from upstream, with the reason for each and when to remove it. `just overrides` prints them.";
      inventory = output: {
        children = builtins.mapAttrs (_: override: {
          what = "upstream ${override.kind}";
          shortDescription = override.reason;
          evalChecks = {
            isUsed = override.usedIn != [ ];
            isReviewed = override.reviewed || !override.active;
          };
        }) output;
      };
    };
    ciChecks = inputs.flake-schemas.exportedSchemas.checks;
    lintChecks = inputs.flake-schemas.exportedSchemas.checks;
    hostedLintChecks = inputs.flake-schemas.exportedSchemas.checks;

    modules = attrsetSchema {
      doc = "nix-config-framework module catalog; exported module leaves also receive isFunctionOrAttrs flake checks.";
      what = "module catalog";
      childWhat = "platform module catalog";
    };
  };
}
