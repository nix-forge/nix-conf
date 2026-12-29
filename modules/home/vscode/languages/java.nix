{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  fixes = import ../../../../overlays/temporary { inherit inputs pkgs; };
in
{
  imports = [ ../default.nix ];
  programs.vscode = {
    catalogExtensionIds = [
      "redhat.java"
      "vscjava.vscode-java-debug"
      "vscjava.vscode-java-test"
      "vscjava.vscode-maven"
      "vscjava.vscode-java-dependency"
    ];
    catalogExtensionOverrides."redhat.java" = fixes.apply "vscode-java-shared-telemetry-setting";

    profiles.default.userSettings = {
      "[java]" = {
        "editor.defaultFormatter" = "redhat.java";
        "editor.tabSize" = 4;
      };

      "java.configuration.updateBuildConfiguration" = "interactive";
      "java.import.gradle.enabled" = true;
      "java.import.maven.enabled" = true;
      "maven.executable.path" = lib.getExe pkgs.maven;
      "maven.executable.preferMavenWrapper" = true;

      # Resolve references and implementations on demand via navigation.
      "java.referencesCodeLens.enabled" = false;
      "java.implementationCodeLens" = "none";
      "java.completion.guessMethodArguments" = "auto";

      "java.jdt.ls.java.home" = "${pkgs.temurin-bin-25}";

      # The tooling JDK runs JDT LS. Project build files/dev shells select
      # target runtimes; do not install unrelated legacy JDKs globally.
    };
  };
}
