{
  imports = [ ../../../shared/local/browsers ];

  programs.helium.preferenceDefaults = {
    helium = {
      browser = {
        layout = 2;
        rounded_frame = true;
        zen_mode = true;
        custom_accelerators."34090" = {
          added = [ "Alt+Meta+KeyS" ];
          removed = [ "Meta+KeyS" ];
        };
      };
      settings = {
        a11y.copy_page_url_shortcut = true;
        behavior.vertical_collapse_shortcut = true;
      };
    };
    ntp = {
      personal_shortcuts_visible = false;
      enterprise_shortcuts_visible = false;
    };
  };
}
