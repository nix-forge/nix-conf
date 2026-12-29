{ pkgs, ... }: {
  # Graphical inspectors for the logged-in user. None needs system scope.
  home.packages = with pkgs; [
    # Multichannel audio connections, without a second audio server.
    qpwgraph
    dconf-editor
  ];
}
