{ config, ... }: {
  # The desktop storage module mounts this cache from the data SSD. Cargo's
  # per-workspace hash keeps intermediates distinct and leaves final outputs local.
  home.file.".cargo/config.toml".text = ''
    [build]
    build-dir = "${config.xdg.cacheHome}/cargo-build/intermediates/{workspace-path-hash}"
  '';
}
