{ pkgs, ... }: {
  reason = "Opening a Java-only Gradle or Maven project activates a second JVM language server.";
  upstream = "https://github.com/Kotlin/kotlin-lsp/blob/main/kotlin-vscode/package-patch-kotlin.json";
  removal = "The Kotlin extension limits automatic JVM startup to Kotlin projects or Kotlin files.";
  inputPath = [ "nix4vscode" ];
  reviewedSources = {
    "nix/decorators" = "2c75d6708a1d39ab87f0ae3d6e6bc9df369e2e68be76137eddfc94b08a0d978c";
    "nix/extensionsFromInfo.nix" = "00ce334aeb4637eab721a95edfb1644a33787eef23e0e1b80b3db75ed077a037";
    "nix/vscode-utils" = "d612fbf4e59b9c5cde46bada711f4be848b12c9a8ab543bb83e2224433a814a8";
  };
  affectedVersions = {
    from = "0.0.86";
    until = "0.0.87";
  };
  apply =
    package:
    package.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.jq ];
      postInstall = (old.postInstall or "") + ''
        manifest="$out/share/vscode/extensions/jetbrains.kotlin-server/package.json"
        jq -e '
          if (.activationEvents | index("onLanguage:kotlin")) == null then
            error("Expected the explicit Kotlin language activation event")
          else
            .activationEvents |= map(select(startswith("workspaceContains:") | not))
          end
        ' "$manifest" > "$manifest.new"
        mv -- "$manifest.new" "$manifest"
      '';
    });
}
