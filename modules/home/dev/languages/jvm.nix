{ pkgs, ... }: {
  home.packages = with pkgs; [
    temurin-bin-25
    maven
    # Standalone Gradle for bootstrapping. Projects can use their own wrapper.
    gradle
    google-java-format
    kotlin
    ktlint
    detekt

    # Covers Maven manifests and Gradle dependency locks.
    osv-scanner
  ];
}
