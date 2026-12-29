{ lib, myLib }:
let
  inherit (myLib.overrides) findUses fingerprint mkRegistry;
  record = {
    reason = "Broken upstream.";
    upstream = "https://example.org/issue";
    removal = "Upstream is fixed.";
    reviewedRevision = "aaa";
    inputPath = [ "source" ];
  };
  records = {
    repair = record // {
      apply = value: value // { repaired = true; };
    };
    ranged = record // {
      affectedVersions = {
        from = "1.0";
        until = "2.0";
      };
      apply = value: value // { repaired = true; };
    };
    ending = record // {
      packageName = "tools.example";
      appliesTo = package: lib.versionOlder package.version "2.0";
      apply = value: value // { repaired = true; };
    };
    setting = record;
    port = removeAttrs record [ "reviewedRevision" ] // {
      packageName = "tools.example";
      supportedVersion = "1.5";
    };
  };
  registryAt =
    rev: version:
    mkRegistry {
      inherit records;
      inputs.source = { inherit rev; };
      packages.tools.example = { inherit version; };
      location = name: "${name}.nix";
    };
  current = registryAt "aaa" "1.5";
  updated = registryAt "bbb" "2.5";
  # Printed for these fixtures by the shell pipeline in lib/overrides/default.nix.
  moduleFingerprint = "1d6faa9e1a76d13f3ab8558a3640158b1f0a54f624a4e37ddc3ef41ed4191058";
  recipeFingerprint = "ebb157c0819ba9ba3ee50e13c0d771cab4eebb2406e4911471a14a766f701f0a";
  sourceRegistry =
    changes:
    mkRegistry {
      records.example = removeAttrs record [ "reviewedRevision" ] // changes;
      inputs.source = {
        outPath = ./fixtures/override-sources;
        rev = "unrelated";
      };
      location = name: "${name}.nix";
    };
  throws = expr: msg: {
    inherit expr;
    expectedError = {
      type = "ThrownError";
      inherit msg;
    };
  };
in
{
  testRepairsReviewedUpstream = {
    expr = current.apply "repair" { version = "1.0"; };
    expected = {
      version = "1.0";
      repaired = true;
    };
  };
  testPassesSettingsThrough = {
    expr = current.apply "setting" { enable = false; };
    expected.enable = false;
  };
  testChangedUpstreamNeedsReview = throws (updated.apply "repair"
    { }
  ) ".*'repair' needs review: upstream revision changed from aaa to bbb(.|\n)*Review repair.nix.*";
  testChangedUpstreamGuardsSettings = throws (updated.apply "setting"
    { }
  ) ".*'setting' needs review.*";
  testVersionBelowRange = throws (current.apply "ranged" {
    version = "0.9";
  }) ".*incoming version 0.9 is outside \\[1.0, 2.0\\).*";
  testUntilIsExclusive = throws (current.apply "ranged" {
    version = "2.0";
  }) ".*incoming version 2.0 is outside.*";
  testMissingVersion = throws (current.apply "ranged"
    { }
  ) ".*incoming version <missing> is outside.*";
  # A repair that ends by itself must not ask for a review afterwards.
  testEndedRepairIsInert = {
    expr = updated.apply "ending" { version = "2.0"; };
    expected.version = "2.0";
  };
  testUnknownOverride = throws (current.apply "missing"
    { }
  ) "Unknown override 'missing'. Known overrides: .*port.*";
  testPortSupport = {
    expr = map (version: updated.supports "port" { inherit version; }) [
      "1.5"
      "1.6"
    ];
    expected = [
      true
      false
    ];
  };
  testPortIsNotApplied = throws (current.apply "port" { }) ".*use `supports`.*";
  testRepairIsNotAPort = throws (current.supports "repair" { }) ".*use `apply`.*";
  testInventoryReportsWithoutFailing = {
    expr = lib.mapAttrs (_: entry: { inherit (entry) kind active reviewed; }) updated.inventory;
    expected = {
      repair = {
        kind = "repair";
        active = true;
        reviewed = false;
      };
      ranged = {
        kind = "repair";
        active = true;
        reviewed = false;
      };
      ending = {
        kind = "repair";
        active = false;
        reviewed = false;
      };
      setting = {
        kind = "setting";
        active = true;
        reviewed = false;
      };
      port = {
        kind = "port";
        active = false;
        reviewed = true;
      };
    };
  };
  testFingerprints = {
    expr = map (path: fingerprint (./fixtures/override-sources + "/${path}")) [
      "module.nix"
      "recipe"
      "missing"
    ];
    expected = [
      moduleFingerprint
      recipeFingerprint
      null
    ];
  };
  # The input's revision no longer matters once a record names its sources.
  testUnchangedSourcesNeedNoReview = {
    expr =
      (sourceRegistry {
        reviewedSources = {
          "module.nix" = moduleFingerprint;
          recipe = recipeFingerprint;
        };
      }).apply
        "example"
        { enable = true; };
    expected.enable = true;
  };
  testChangedSourceNeedsReview = throws (
    (sourceRegistry { reviewedSources."module.nix" = "old"; }).apply
      "example"
      { }
  ) ".*needs review: upstream source module.nix changed from old to ${moduleFingerprint}(.|\n)*";
  testMissingSourceNeedsReview = throws (
    (sourceRegistry { reviewedSources."gone.nix" = "old"; }).apply
      "example"
      { }
  ) ".*upstream source gone.nix changed from old to <missing>(.|\n)*";
  testMissingSourceCannotBeReviewed = throws (
    (sourceRegistry { reviewedSources."gone.nix" = null; }).apply
      "example"
      { }
  ) ".*upstream source gone.nix changed from (.|\\n)*";
  testSourcesExcludeRevision = throws (
    (sourceRegistry {
      reviewedRevision = "unrelated";
      reviewedSources."module.nix" = moduleFingerprint;
    }).apply
      "example"
      { }
  ) ".*expected reviewedSources or reviewedRevision, not both(.|\n)*";
  testSourcesMustNameAPath = throws ((sourceRegistry { reviewedSources = { }; }).apply "example"
    { }
  ) ".*expected at least one path in reviewedSources(.|\n)*";
  testInventoryReportsSources = {
    expr = {
      inherit
        ((sourceRegistry {
          reviewedSources = {
            "module.nix" = moduleFingerprint;
            "gone.nix" = "old";
          };
        }).inventory.example
        )
        reviewed
        currentSources
        ;
    };
    expected = {
      reviewed = false;
      currentSources = {
        "module.nix" = moduleFingerprint;
        "gone.nix" = null;
      };
    };
  };
  testFindUses = {
    expr = findUses {
      root = ./fixtures;
      directories = [ "overrides" ];
    };
    expected = {
      repair = [
        "overrides/first.nix"
        "overrides/nested/second.nix"
      ];
      wrapped = [ "overrides/first.nix" ];
      port = [ "overrides/nested/second.nix" ];
    };
  };
}
