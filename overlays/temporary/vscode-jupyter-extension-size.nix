_: {
  reason = "VS Code backfills extension size by scanning through Jupyter's temp symlink into /tmp and trying to edit its immutable manifest.";
  upstream = "https://github.com/NixOS/nixpkgs/blob/04906337b6d53e8bb0eaf0470ae9f070a4d4eb55/pkgs/applications/editors/vscode/extensions/ms-toolsai.jupyter/default.nix";
  removal = "The upstream extension supplies its size or VS Code skips the size backfill for this Nix store package.";
  reviewedSources = {
    "pkgs/applications/editors/vscode/extensions/ms-toolsai.jupyter" =
      "c14e34b0884e98d415fd92f044e47e646b4a944a606cca387d1e23368b9d9fd2";
  };
  inputPath = [ "nixpkgs" ];
  affectedVersions = {
    from = "2025.9.1";
    until = "2025.9.2";
  };
  apply =
    package:
    package.overrideAttrs (old: {
      postInstall = (old.postInstall or "") + ''
        extension="$out/share/vscode/extensions/ms-toolsai.jupyter"
        # du counts the packaged files without following the writable temp link.
        bytes="$(du -s -B1 --apparent-size -- "$extension" | cut -f1)"
        jq --argjson size "$bytes" '.__metadata.size = $size' "$extension/package.json" \
          | sponge "$extension/package.json"
      '';
    });
}
