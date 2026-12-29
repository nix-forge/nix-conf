{
  lib,
  myLib,
  pkgs,
  ...
}:
let
  ignoredExtensions = [
    "com.apple.news.openinnews"
    "com.apple.freeform.sharingextension"
    "com.apple.dt.Instruments.InstrumentsShareExtension"
    "com.apple.journal.JournalShareExtension"
  ];

  reconcileSharing = myLib.writers.writeShellApplication { inherit pkgs; } {
    name = "reconcile-macos-sharing";
    text = ''
      for extension in ${lib.escapeShellArgs ignoredExtensions}; do
        match=(-P native -P maccatalyst -p com.apple.share-services -i "$extension")
        election=$(/usr/bin/pluginkit -m "''${match[@]}")
        if [[ -z "$election" || "$election" == '- '* ]]; then
          continue
        fi

        /usr/bin/pluginkit -e ignore "''${match[@]}"
        election=$(/usr/bin/pluginkit -m "''${match[@]}")
        if [[ "$election" != '- '* ]]; then
          printf >&2 'Could not hide macOS Sharing extension %s\n' "$extension"
          exit 1
        fi
      done
    '';
  };
in
{
  # Removing an ID releases it from activation. macOS retains the last election
  # until it is changed again in System Settings.
  home.activation.reconcileMacosSharing = lib.hm.dag.entryAfter [ "copyApps" "writeBoundary" ] ''
    run ${lib.getExe reconcileSharing}
  '';
}
