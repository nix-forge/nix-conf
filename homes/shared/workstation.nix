# Selectors shared by the personal workstation homes. Each home appends the ones
# specific to its platform.
{ modules, root }: with modules;
[
  (root + "/hosts/shared/local/t3-home.nix")
  (root + "/homes/shared/local/developer-preferences.nix")
  (root + "/homes/shared/local/jj.nix")

  # Base
  determinate
  nix-settings
  registry
  cache
  nixSeal
  xdg
  fonts
  desktop-optional-emoji-fonts
  stylix
  stylix-targets-zen-browser

  # Development
  dev
  ssh
  ssh-keychain-identities
  services-ssh-forwards
  vscode
  vscode-languages
  vscode-ai
  vscode-defaultvisual
  neovim
  neovim-defaulteditor
  terminals-ghostty
  terminals-ghostty-defaultterminal

  # Desktop applications
  keyboard-macos-shortcuts
  desktop-dictation
  firefox
  zen-browser
  helium-browser
  chrome
  bitwarden
  discord
  signal
  zoom
  mpv
  moonfin
  feishin
  spotify
  lightcraft
  prismlauncher
]
