# Render the flake's `overrides` output for `just overrides [name]`.
# One name prints the full record; otherwise print a summary of each override,
# with the ones that need attention first.
def status:
  if .usedIn == [] then "unused"
  elif .kind == "port" and (.active | not) then "waiting for a port"
  elif .active | not then "no longer needed"
  elif .reviewed | not then "needs review"
  else "active" end;

def heading:
  {
    "unused": "Not used anywhere: remove the record",
    "needs review": "Needs review: upstream changed since the last check",
    "waiting for a port": "Waiting for a port: upstream moved to another version",
    "no longer needed": "No longer needed: remove the record and its uses",
    "active": "Active"
  }[.];

def version:
  if .supportedVersion then " \(.package) \(.supportedVersion)"
  elif .affectedVersions then " from \(.affectedVersions.from) until \(.affectedVersions.until)"
  else "" end;

def summary:
  "  \(.key)  (\(.value.kind), \(.value.input)\(.value | version))",
  "    Why:    \(.value.reason)",
  "    Used:   \(.value.usedIn | join(", "))",
  "    Remove: \(.value.removal)",
  "";

def details:
  summary,
  "    Status:   \(.value | status)",
  "    Upstream: \(.value.upstream)",
  (.value | select(.reviewedRevision) | "    Reviewed: \(.reviewedRevision)", "    Current:  \(.currentRevision)"),
  (.value | select(.reviewedSources) | .currentSources as $current
    | .reviewedSources | to_entries[]
    | if $current[.key] == .value then "    Source:   \(.key) (unchanged)"
      else "    Source:   \(.key)",
        "      reviewed \(.value)",
        "      current  \($current[.key] // "missing")" end),
  (.value.evidence[] | "    Evidence: \(.)");

if $name != "" then
  if has($name) then { key: $name, value: .[$name] } | details
  else error("unknown override '\($name)'; run `just overrides` to list them") end
else
  to_entries as $all
  | ("unused", "needs review", "waiting for a port", "no longer needed", "active") as $status
  | [$all[] | select(.value | status == $status)]
  | select(length > 0)
  | "\($status | heading) (\(length))", "", (sort_by(.key)[] | summary)
end
