{ pkgs, ... }: {
  reason = "Red Hat Java and the shared YAML extension both register redhat.telemetry.enabled, causing a duplicate setting warning.";
  upstream = "https://github.com/redhat-developer/vscode-redhat-telemetry/issues/137";
  removal = "The Java and YAML extension manifests can register settings together without declaring the same telemetry key.";
  inputPath = [ "nix4vscode" ];
  reviewedSources = {
    "nix/decorators" = "2c75d6708a1d39ab87f0ae3d6e6bc9df369e2e68be76137eddfc94b08a0d978c";
    "nix/extensionsFromInfo.nix" = "00ce334aeb4637eab721a95edfb1644a33787eef23e0e1b80b3db75ed077a037";
    "nix/vscode-utils" = "d612fbf4e59b9c5cde46bada711f4be848b12c9a8ab543bb83e2224433a814a8";
  };
  affectedVersions = {
    from = "1.58.0";
    until = "1.58.1";
  };
  apply =
    package:
    package.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.jq ];
      postInstall = (old.postInstall or "") + ''
        manifest="$out/share/vscode/extensions/redhat.java/package.json"
        jq -e '
          "redhat.telemetry.enabled" as $setting
          | if ([.contributes.configuration[].properties | objects | select(has($setting))] | length) != 1 then
              error("Expected exactly one Java declaration for the shared Red Hat telemetry setting")
            else
              del(.contributes.configuration[].properties[$setting])
            end
        ' "$manifest" > "$manifest.new"
        mv -- "$manifest.new" "$manifest"
      '';
    });
}
