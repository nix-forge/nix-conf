# A registry for deviations from upstream that should end one day. Each record
# says why it exists and when to remove it; the code it covers asks the registry
# before deviating, so a record cannot outlive or silently miss its upstream.
#
# A record holds:
#   reason, upstream, removal  why it exists, where to look, when to remove it
#   inputPath                  the flake input that owns the upstream source
# and one of:
#   apply             a repair: a function from the upstream value to the repaired one
#   supportedVersion  a port: works with this version of `packageName` only
#   neither           settings, kept in the module that needs them
#
# Repairs and settings also say what they were last checked against, with one of:
#   reviewedSources   upstream paths in the input, each with its `fingerprint`
#   reviewedRevision  the revision of the input
# Optional: `affectedVersions` (an interval outside which
# evaluation fails), `appliesTo` with `packageName` (a predicate that ends the
# deviation by itself) and `evidence` (links to earlier verification).
{ lib }:
let
  guard = import ./guard.nix { inherit lib; };

  kindOf =
    record:
    if record ? supportedVersion then
      "port"
    else if record ? apply then
      "repair"
    else
      "setting";

  # SHA-256 of a file. For a directory, SHA-256 of one "<SHA-256>  ./<path>" line
  # per file below it in byte order of the paths, as
  # `find . \( -type f -o -type l \) -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum`
  # prints there; it must hold no symlink to a directory. Null for a missing path.
  fingerprint =
    path:
    if !builtins.pathExists path then
      null
    else if builtins.readFileType path == "directory" then
      builtins.hashString "sha256" (
        lib.concatMapStrings (file: "${builtins.hashFile "sha256" (path + "/${file}")}  ./${file}\n") (
          lib.sort lib.lessThan (
            map (
              file: builtins.unsafeDiscardStringContext (lib.removePrefix "${toString path}/" (toString file))
            ) (lib.filesystem.listFilesRecursive path)
          )
        )
      )
    else
      builtins.hashFile "sha256" path;

  applies =
    record: package:
    if record ? supportedVersion then
      package.version or null == record.supportedVersion
    else
      (record.appliesTo or (_: true)) package;
in
{
  inherit fingerprint;

  # records:  attribute set of records
  # inputs:   the flake inputs that `inputPath` refers to
  # packages: the package set before any repair, for predicates; null if unknown
  # location: names the file of a record in error messages
  mkRegistry =
    {
      records,
      inputs,
      packages ? null,
      location ? name: "the record '${name}'",
    }:
    let
      get =
        name:
        records.${name}
          or (throw "Unknown override '${name}'. Known overrides: ${lib.concatStringsSep ", " (lib.attrNames records)}");
      inputOf = record: lib.getAttrFromPath record.inputPath inputs;
      revisionOf = record: (inputOf record).rev or "<unversioned input>";
      sourcesOf =
        record: lib.mapAttrs (path: _: fingerprint (inputOf record + "/${path}")) record.reviewedSources;
      isReviewed =
        record:
        if record ? reviewedSources then
          !(record ? reviewedRevision)
          && record.reviewedSources != { }
          && !lib.elem null (lib.attrValues (sourcesOf record))
          && sourcesOf record == record.reviewedSources
        else
          record.reviewedRevision == revisionOf record;
      packageOf = record: lib.getAttrFromPath (lib.splitString "." record.packageName) packages;
      port =
        name:
        let
          record = get name;
        in
        if kindOf record == "port" then
          record
        else
          throw "Override '${name}' has no supportedVersion; use `apply`.";
    in
    {
      # Return the repaired upstream value, or the given settings, once the
      # upstream they were written for is confirmed to be the reviewed one.
      apply =
        name: value:
        let
          record = get name;
          reviewed = guard {
            inherit name record;
            location = location name;
            currentRevision = revisionOf record;
            currentSources = sourcesOf record;
          } value;
        in
        if kindOf record == "port" then
          throw "Override '${name}' is tied to a package version; use `supports`."
        else if applies record value then
          builtins.seq reviewed ((record.apply or lib.id) reviewed)
        else
          value;

      # Whether a port works with this package. The caller owns the fallback.
      supports = name: applies (port name);
      supportedVersion = name: (port name).supportedVersion;

      # Every record as plain data. Unlike `apply`, this never fails on an
      # upstream change, so it can report what needs a review.
      inventory = lib.mapAttrs (
        _: record:
        {
          inherit (record) reason upstream removal;
          kind = kindOf record;
          input = lib.concatStringsSep "." record.inputPath;
          active = packages == null || !(record ? packageName) || applies record (packageOf record);
          reviewed = kindOf record == "port" || isReviewed record;
          evidence = record.evidence or [ ];
        }
        // lib.optionalAttrs (record ? packageName) { package = record.packageName; }
        // lib.optionalAttrs (record ? supportedVersion) { inherit (record) supportedVersion; }
        // lib.optionalAttrs (record ? affectedVersions) { inherit (record) affectedVersions; }
        // lib.optionalAttrs (record ? reviewedRevision) {
          inherit (record) reviewedRevision;
          currentRevision = revisionOf record;
        }
        // lib.optionalAttrs (record ? reviewedSources) {
          inherit (record) reviewedSources;
          currentSources = sourcesOf record;
        }
      ) records;
    };

  # Map each override to the files below `directories` that name it, by reading
  # the calls `apply "name"`, `supports "name"` and `supportedVersion "name"`.
  findUses =
    { root, directories }:
    let
      prefix = "${toString root}/";
      namesIn =
        file:
        lib.concatMap (match: lib.optional (lib.isList match) (lib.last match)) (
          builtins.split "\\.(apply|supports|supportedVersion)[[:space:]]+\"([A-Za-z0-9_-]+)\"" (
            builtins.readFile file
          )
        );
      uses =
        lib.concatMap
          (
            file:
            map (name: {
              inherit name;
              value = lib.removePrefix prefix (toString file);
            }) (lib.unique (namesIn file))
          )
          (
            lib.filter (file: lib.hasSuffix ".nix" (toString file)) (
              lib.concatMap (directory: lib.filesystem.listFilesRecursive (root + "/${directory}")) directories
            )
          );
    in
    lib.mapAttrs (_: map (use: use.value)) (lib.groupBy (use: use.name) uses);
}
