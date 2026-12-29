{ lib }:
# Pass a value through only while the upstream it came from is the reviewed one.
{
  name,
  record,
  location,
  currentRevision,
  currentSources,
}:
value:
let
  fail =
    detail:
    throw ''
      Override '${name}' needs review: ${detail}
      Reason: ${record.reason}
      Upstream: ${record.upstream}
      Remove when: ${record.removal}
      Review ${location}. Do not advance the guard without checking the unmodified upstream.
    '';
  reviewedRevision = record.reviewedRevision or "";
  changedSources = lib.filterAttrs (
    path: reviewed: currentSources.${path} == null || currentSources.${path} != reviewed
  ) (record.reviewedSources or { });
  describeSource =
    path: reviewed:
    let
      current = currentSources.${path};
    in
    "upstream source ${path} changed from ${toString reviewed} to ${
      if current == null then "<missing>" else current
    }";
  affected = record.affectedVersions or null;
  version = value.version or null;
in
if record.reason == "" || record.upstream == "" || record.removal == "" then
  fail "missing lifecycle metadata"
else if record ? reviewedSources && record ? reviewedRevision then
  fail "expected reviewedSources or reviewedRevision, not both"
else if record ? reviewedSources && record.reviewedSources == { } then
  fail "expected at least one path in reviewedSources"
else if changedSources != { } then
  fail (lib.concatStringsSep "; " (lib.mapAttrsToList describeSource changedSources))
else if
  !(record ? reviewedSources) && (reviewedRevision == "" || currentRevision != reviewedRevision)
then
  fail "upstream revision changed from ${reviewedRevision} to ${currentRevision}"
else if affected == null then
  value
else if !(affected ? from && affected ? until && lib.versionOlder affected.from affected.until) then
  fail "expected a nonempty version interval [from, until)"
else if
  version == null
  || lib.versionOlder version affected.from
  || lib.versionAtLeast version affected.until
then
  fail "incoming version ${
    if version == null then "<missing>" else version
  } is outside [${affected.from}, ${affected.until})"
else
  value
