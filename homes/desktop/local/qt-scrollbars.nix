{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.lib) liquidGlass;
  baseTheme = lib.findFirst (
    theme: lib.getName theme == "base16-kvantum"
  ) null config.qt.kvantum.themes;
  themeName = "DesktopKvantum";
  baseDir = "${baseTheme}/share/Kvantum/Base16Kvantum";
  # Menus paint the compositor's glass key once and leave a clear margin for its
  # shadow; the rows are inset so that their highlight can have round corners.
  glassMenus = lib.optionalString liquidGlass.enable ''
    sed -i \
      -e 's/^menu_shadow_depth=.*/menu_shadow_depth=18/' \
      -e 's/^popup_blurring=.*/popup_blurring=false/' \
      -e 's/^spread_menuitems=.*/spread_menuitems=false/' \
      -e '/^\[Menu\]$/,/^$/s/^\(frame\.[a-z]*\)=3$/\1=8/' \
      "$out/${themeName}.kvconfig"
    sed 's/fill-opacity:0\.3"/fill-opacity:${toString liquidGlass.mask}"/' \
      ${./config/glass/kvantum-menu.svg} > menu.svg
    # Replace the theme's menu elements, and let the tooltip use its full
    # opacity. A theme with other elements needs another look at the replacement.
    elements='id="(menu-(normal|shadow)|menuitem-normal)(-[a-z-]+)?"'
    [ "$(grep -Ec "$elements" "$out/${themeName}.svg")" = 30 ]
    {
      sed -E \
        -e "/<g [^>]*$elements/,/<\/g>/d" \
        -e "/$elements.*\/>/d" \
        -e '/id="tooltip-normal/,/<\/g>/s/opacity:0\.95;//' \
        -e '/<\/svg>/d' \
        "$out/${themeName}.svg"
      cat menu.svg
      echo '</svg>'
    } > theme.svg
    mv theme.svg "$out/${themeName}.svg"
  '';
  # Kvantum already supplies the transient trackless scrollbar. Keep its
  # geometry and use the desktop's neutral thumb colors in all three states.
  theme = pkgs.runCommandLocal themeName { } ''
    mkdir -p "$out"
    install -m 644 "${baseDir}/Base16Kvantum.kvconfig" "$out/${themeName}.kvconfig"
    awk -v color='#${config.lib.stylix.colors.base05}' '
      /id="/ {
        alpha = ""
        if ($0 ~ /id="scrollbarslider-normal([-"])/) alpha = "0.36"
        if ($0 ~ /id="scrollbarslider-(focused|pressed)([-"])/) alpha = "0.52"
      }
      alpha != "" {
        changed += gsub(/fill:#[[:xdigit:]]+/, "fill:" color ";fill-opacity:" alpha)
      }
      { print }
      END { if (changed == 0) exit 1 }
    ' "${baseDir}/Base16Kvantum.svg" > "$out/${themeName}.svg"
    ${glassMenus}
  '';
in
lib.mkIf (config.qt.kvantum.enable && baseTheme != null) {
  qt.kvantum.settings.General.theme = lib.mkForce themeName;
  xdg.configFile."Kvantum/${themeName}" = {
    source = theme;
    recursive = true;
  };
}
