{ lib, pkgs }:
let
  autofill = "autofill_login";
  chromeLinux = "Ctrl+Shift+K";
  geckoAndHeliumLinux = "Ctrl+Shift+L";
  mac = "Command+Shift+L";
in
{
  inherit chromeLinux geckoAndHeliumLinux mac;

  # Chromium's commands table is keyed by platform and chord. Reconcile the
  # one browser-scoped command while preserving the user's other assignments.
  chromiumProfile =
    {
      profileDirectory,
      processName,
      platform,
      chord,
      extension,
    }:
    let
      pgrep =
        if pkgs.stdenv.hostPlatform.isDarwin then "/usr/bin/pgrep" else lib.getExe' pkgs.procps "pgrep";
      prefs = "${profileDirectory}/Preferences";
      singletonLock = "${dirOf profileDirectory}/SingletonLock";
    in
    pkgs.writeShellApplication {
      name = "configure-bitwarden-${lib.replaceStrings [ " " ] [ "-" ] processName}-shortcut";
      runtimeInputs = [
        pkgs.coreutils
        pkgs.jq
      ];
      text = ''
        browser_running() {
          local status
          if ${pgrep} -u "$EUID" -x ${lib.escapeShellArg processName} >/dev/null; then
            return 0
          else
            status=$?
            if [[ "$status" != 1 ]]; then
              printf '%s\n' 'Could not determine whether the browser is running.' >&2
              exit 1
            fi
          fi
          [[ -L ${lib.escapeShellArg singletonLock} ]]
        }

        if browser_running; then
          printf '%s\n' 'Browser is running; leaving its Bitwarden shortcut for the next configuration update.' >&2
          exit 0
        fi

        prefs=${lib.escapeShellArg prefs}
        mkdir -p -- ${lib.escapeShellArg profileDirectory}
        umask 077
        temporary=$(mktemp -- "$prefs.bitwarden.XXXXXX")
        trap 'rm -f -- "$temporary"' EXIT
        input="$prefs"
        input_args=()
        if [[ ! -f "$prefs" ]]; then
          input_args=(-n)
          input=/dev/null
        fi

        jq -ce "''${input_args[@]}" \
          --arg prefix ${lib.escapeShellArg "${platform}:"} \
          --arg key ${lib.escapeShellArg "${platform}:${chord}"} \
          --arg extension ${lib.escapeShellArg extension} \
          --arg command ${lib.escapeShellArg autofill} '
            def owned: .extension == $extension and .command_name == $command;
            if . == null then {}
            elif type == "object" then .
            else error("Chromium Preferences must contain an object")
            end
            | (.extensions.commands // {}) as $commands
            | if $commands[$key] != null and ($commands[$key] | owned | not)
              then error("Bitwarden shortcut already belongs to another browser command")
              else .extensions.commands = ($commands
                | with_entries(select((.key | startswith($prefix) | not) or (.value | owned | not)))
                | .[$key] = {extension: $extension, command_name: $command, global: false})
              end
          ' "$input" > "$temporary"
        if [[ -f "$prefs" ]] && jq -e --slurpfile desired "$temporary" '. == $desired[0]' "$prefs" >/dev/null; then
          exit 0
        fi
        if ! browser_running; then
          mv -T -- "$temporary" "$prefs"
        fi
      '';
    };
}
