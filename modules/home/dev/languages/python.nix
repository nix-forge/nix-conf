{ pkgs, ... }: {
  home.packages = with pkgs; [
    python3

    uv
    ruff
    ty
    bandit

    mypy
    pyright
  ];
}
