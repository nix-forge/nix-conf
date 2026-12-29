{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.vscode;
  # nix4vscode's overlay only selects this catalog by system, and applying an
  # overlay would instantiate a second package set to do so. Use the overlay
  # again if it starts to build extensions from the caller's package set.
  catalog = inputs.nix4vscode.lib.${pkgs.stdenv.hostPlatform.system};
  packageVersion = if cfg.package == null then null else cfg.package.version or null;
  override =
    extension: (cfg.catalogExtensionOverrides.${extension.vscodeExtUniqueId} or lib.id) extension;
in
{
  options.programs.vscode = {
    extensionCompatibilityVersion = lib.mkOption {
      type = lib.types.str;
      default = if packageVersion == null then pkgs.vscode.version else packageVersion;
      defaultText = lib.literalExpression "programs.vscode.package.version or pkgs.vscode.version";
      description = ''
        Editor version used to select compatible stable catalog extensions.
        Set this explicitly for an externally installed or unversioned editor;
        those cases otherwise use the pinned Nixpkgs VS Code version.
      '';
    };

    catalogExtensionIds = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "golang.go" ];
      description = ''
        Marketplace extensions for the default profile, as `publisher.name`.
        Every definition is resolved in one catalog lookup; each separate
        lookup costs gigabytes of evaluator memory.
      '';
    };

    catalogExtensionOverrides = lib.mkOption {
      type = lib.types.attrsOf (lib.types.functionTo lib.types.package);
      default = { };
      example = lib.literalExpression ''
        { "golang.go" = extension: extension.overrideAttrs { dontStrip = true; }; }
      '';
      description = "Changes to resolved catalog extensions, keyed by lowercase extension ID.";
    };
  };

  config = {
    lib.vscode.catalogExtensions =
      # Nixpkgs can omit the patch component, which the catalog parser requires.
      extensionIds:
      map override (
        catalog.forVscodeVersion (lib.versions.pad 3 cfg.extensionCompatibilityVersion) extensionIds
      );

    programs.vscode.profiles = lib.mkIf (cfg.catalogExtensionIds != [ ]) {
      default.extensions = config.lib.vscode.catalogExtensions cfg.catalogExtensionIds;
    };

    assertions = lib.mkIf cfg.enable [
      {
        assertion = cfg.extensionCompatibilityVersion != "";
        message = "VS Code extensionCompatibilityVersion must name an editor version.";
      }
    ];
  };
}
