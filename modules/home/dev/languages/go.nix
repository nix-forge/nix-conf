{ config, pkgs, ... }: {
  programs.go = {
    enable = true;
    env = {
      GOPATH = "${config.xdg.dataHome}/go";
      GOMODCACHE = "${config.xdg.cacheHome}/go/mod";
      GOCACHE = "${config.xdg.cacheHome}/go-build";
      # Projects that need another compiler can supply it in their Nix dev shell.
      GOTOOLCHAIN = "local";
    };
    telemetry.mode = "off";
  };

  home.packages = with pkgs; [
    gopls
    delve
  ];
}
