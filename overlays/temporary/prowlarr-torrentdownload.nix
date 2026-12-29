{ myLib, pkgs, ... }: {
  reason = "TorrentDownload drops music title separators and fails searches containing apostrophes.";
  upstream = "https://github.com/Prowlarr/Indexers/blob/087e4e662a2bcf71e8d4e45c7bb35434b7f78a19/definitions/v11/torrentdownload.yml";
  removal = "The pinned definition normalizes apostrophe searches and returns parseable music release titles; repeat the Lidarr release-search regression before removal.";
  # Review Cardigann parser changes with nixpkgs. The definition itself remains
  # independently pinned by its fetch hash, and patch application fails on drift.
  reviewedSources = {
    "pkgs/by-name/pr/prowlarr" = "ba665cede63e25df7bd82ce849c10c5e024f0c8604a96634db614cd37d4d89e0";
  };
  inputPath = [ "nixpkgs" ];
  apply =
    source:
    pkgs.runCommand "torrentdownload-music-definition" { nativeBuildInputs = [ pkgs.patch ]; } (
      myLib.writers.renderBashText { inherit pkgs; }
        {
          name = "torrentdownload-music-definition.sh";
          text = ''
            # shellcheck shell=bash
            # Nix builder/activation callers and rendered fragments provide external variables.
            # shellcheck disable=SC2154
            cp @source@ torrentdownload.yml
            chmod u+w torrentdownload.yml
            patch --fuzz=0 -p1 <@patches_prowlarr_torrentdownload_patch@
            cp torrentdownload.yml "$out"
          '';
        }
        {
          inherit source;
          patches_prowlarr_torrentdownload_patch = ./patches/prowlarr-torrentdownload.patch;
        }
    );
}
