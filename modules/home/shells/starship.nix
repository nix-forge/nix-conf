{ lib, ... }:
let
  mkDefaults = import ../.mk-defaults.nix lib;
in
{
  programs.starship = {
    enable = lib.mkDefault true;

    settings = mkDefaults {
      add_newline = false;
      # Keep a slow project or network filesystem from delaying every prompt.
      command_timeout = 250;
      scan_timeout = 30;

      format = lib.concatStrings [
        "$username"
        "$hostname"
        "$directory"
        "$character"
      ];

      # `$all` probes every language and tool integration on every prompt.
      # These modules keep the useful context without the constant overhead.
      right_format = "$git_branch$git_status$git_state$direnv$cmd_duration$status";

      character = {
        success_symbol = "[❯](bold green)";
        error_symbol = "[❯](bold red)";
        vicmd_symbol = "[❮](bold yellow)";
      };

      # These stay hidden locally and make an SSH prompt unmistakable without
      # spending space on the common case.
      username = {
        format = "[$user]($style)@";
        show_always = false;
        style_user = "bold yellow";
        style_root = "bold red";
      };

      hostname = {
        format = "[$hostname]($style) ";
        ssh_only = true;
        style = "bold yellow";
        trim_at = ".";
      };

      directory = {
        style = "bold blue";
        truncation_length = 3;
        truncate_to_repo = true;
        read_only = " ";
        read_only_style = "bold red";
      };

      cmd_duration = {
        min_time = 2000;
        format = "[ 󱫍 $duration]($style) ";
        style = "yellow";
      };

      git_branch = {
        symbol = " ";
        format = "[$symbol$branch(:$remote_branch)]($style) ";
      };

      git_status = {
        stashed = " ";
        conflicted = " ";
        ahead = "⇡\${count}";
        behind = "⇣\${count}";
        diverged = "⇕";
        up_to_date = "";
        untracked = "?\${count}";
        modified = "•\${count}";
        staged = "+\${count}";
        renamed = "»\${count}";
        deleted = "✘\${count}";
      };

      git_state = {
        format = "([ $state( $progress_current/$progress_total)]($style)) ";
        style = "bold red";
      };

      status = {
        disabled = false;
        format = "[$symbol$common_meaning$signal_name$maybe_int]($style) ";
        map_symbol = true;
        pipestatus = true;
        recognize_signal_code = true;
        style = "bold red";
        success_symbol = "";
        symbol = " ";
        not_executable_symbol = " ";
        not_found_symbol = " ";
        sigint_symbol = " ";
        signal_symbol = "⚡ ";

      };

      package = {
        symbol = "󰏗 ";
      };

      nix_shell = {
        disabled = true; # Not super useful as it will just display "impure (nix-shell-env)"
        symbol = " ";
        heuristic = true;
      };

      python = {
        symbol = "󰌠 ";
      };

      conda = {
        symbol = " ";
      };

      bun = {
        symbol = " ";
      };

      nodejs = {
        symbol = " ";
      };

      container = {
        symbol = " ";
      };

      docker_context = {
        symbol = " ";
      };

      c = {
        symbol = " ";
      };

      cpp = {
        symbol = " ";
      };

      cmake = {
        symbol = " ";
      };

      os.symbols = {
        NixOS = " ";
        Macos = " ";
        Linux = " ";
      };
    };
  };
}
