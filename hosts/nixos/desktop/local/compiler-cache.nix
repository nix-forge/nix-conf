_: {
  # A compiler cache shared by sandboxed builds, so a change to a locally patched
  # package recompiles the files it touched instead of the whole program. A
  # package opts in itself and builds without the cache where it is absent.
  # `nix-ccache --show-stats` reports hits.
  programs.ccache.enable = true;
  # The "?" keeps every build working before the directory has been created.
  nix.settings.extra-sandbox-paths = [ "/var/cache/ccache?" ];
}
