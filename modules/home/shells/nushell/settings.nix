{ config, lib, ... }:
let
  keybindings = [
    {
      name = "delete_previous_word";
      modifier = "control";
      keycode = "char_w";
      mode = [
        "emacs"
        "vi_insert"
      ];
      event.edit = "backspaceword";
    }
    {
      name = "delete_to_line_start";
      modifier = "control";
      keycode = "char_u";
      mode = [
        "emacs"
        "vi_insert"
      ];
      event.edit = "cutfromlinestart";
    }
  ];
in
{
  programs.nushell = {
    enable = true;
    # env.nix renders home.sessionVariables with Nushell-compatible quoting.
    loadSessionVariables = false;

    # DOCS: https://github.com/nushell/nushell/tree/main/crates/nu-utils/src/default_files
    settings = {
      # Remove the welcome banner message
      show_banner = false;

      ls = {
        use_ls_colors = true;
      };

      rm = {
        always_trash = true;
      };

      edit_mode = "vi";

      cursor_shape = {
        emacs = "line";
        vi_insert = "line";
        vi_normal = "block";
      };

      completions = {
        algorithm = "fuzzy";
        case_sensitive = false;
        quick = true;
        partial = true;
        use_ls_colors = true;

        external = {
          enable = true;
          max_results = 100;
          completer = null;
        };
      };

      use_kitty_protocol = config.programs.kitty.enable;

      shell_integration = {
        osc2 = true;
        osc7 = true;
        osc8 = true;
        osc133 = true;
        osc633 = config.programs.vscode.enable;
        reset_application_mode = true;
      };

      bracketed_paste = true;

      use_ansi_coloring = true;

      error_style = "fancy";

      table = {
        mode = "rounded";
        index_mode = "always";
        show_empty = true;
        padding = {
          left = 1;
          right = 1;
        };
        trim = {
          methodology = "wrapping";
          wrapping_try_keep_words = true;
        };
        header_on_separator = false;
      };
    };

    # These are terminal control sequences on both platforms. Ghostty's macOS
    # Option/Delete bindings send the same Ctrl-W and Ctrl-U bytes.
    extraConfig = ''
      $env.config.keybindings ++= ${lib.hm.nushell.toNushell { } keybindings}
    '';
  };
}
