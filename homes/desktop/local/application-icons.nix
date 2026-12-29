# The desktop's symbols in applications that ship icons of their own. GTK, Qt and the
# shell already get them from the icon theme and need nothing here.
{
  config,
  lib,
  self,
  system,
  ...
}:
let
  symbols = self.packages.${system}.noctalia-application-symbols;

  browserIcons = package: {
    # An @import only counts before every other rule of the file.
    userChrome = lib.mkBefore ''
      @import url("file://${symbols.gecko package}/icons.css");
    '';
    # Gecko passes its icon colours to its own pictures only, unless told otherwise.
    settings."svg.context-properties.content.enabled" = true;
  };
in
{
  programs = {
    firefox.profiles.default = browserIcons config.programs.firefox.package;
    zen-browser.profiles.default = browserIcons config.programs.zen-browser.package;

    # File icons stay with the Stylix target: their colours tell languages apart.
    vscode.profiles.default = {
      extensions = [ symbols ];
      userSettings."workbench.productIconTheme" = lib.mkForce "noctalia-symbols";
    };
  };
}
