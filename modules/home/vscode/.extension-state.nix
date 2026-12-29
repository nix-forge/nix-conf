{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.vscode;
  extensions = cfg.profiles.default.extensions or [ ];
  localDir = ".vscode/extensions";
  remoteDir = ".vscode-server/extensions";
  mutableLocal = cfg.mutableExtensionsDir && lib.attrNames cfg.profiles == [ "default" ];
  writableDirs = lib.optional mutableLocal localDir ++ lib.optional cfg.remote.enable remoteDir;
  extensionSubdir = "share/vscode/extensions";
  extensionEntries = lib.concatMap (
    extension:
    map (id: { inherit extension id; }) (
      if extension ? vscodeExtUniqueId then
        [ extension.vscodeExtUniqueId ]
      else
        lib.attrNames (builtins.readDir "${extension}/${extensionSubdir}")
    )
  ) extensions;

  # New child names avoid colliding with links visible through the legacy
  # whole-directory symlink during Home Manager's pre-activation check.
  localLinks = lib.listToAttrs (
    map ({ id, ... }: {
      name = "${localDir}/${id}";
      value.target = lib.mkForce "${localDir}/nix-${id}";
    }) extensionEntries
  );
  remoteLinks = lib.listToAttrs (
    map ({ extension, id }: {
      name = "${remoteDir}/nix-${id}";
      value.source = "${extension}/${extensionSubdir}/${id}";
    }) extensionEntries
  );
  remotePath = "${config.home.homeDirectory}/${remoteDir}";
in
{
  config = lib.mkIf cfg.enable {
    home.file = lib.mkMerge [
      (lib.mkIf mutableLocal localLinks)
      (lib.mkIf cfg.remote.enable (
        remoteLinks
        // {
          # The remote server rebuilds its writable index on its next scan.
          "${remoteDir}/.extensions-immutable.json" = {
            text = pkgs.vscode-utils.toExtensionJson extensions;
            onChange = ''
              run rm -f -- ${lib.escapeShellArg "${remotePath}/extensions.json"} \
                ${lib.escapeShellArg "${remotePath}/.init-default-profile-extensions"}
            '';
          };
        }
      ))
    ];

    # Remove only old Home Manager links. Preserve existing writable extension
    # directories and refuse to replace links that belong to another owner.
    home.activation.migrateVscodeExtensionDirectories = lib.mkIf (writableDirs != [ ]) (
      lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
        legacyLinks=()
        for directory in ${lib.escapeShellArgs writableDirs}; do
          path="$HOME/$directory"
          if [[ -L "$path" ]]; then
            case "$(${lib.getExe' pkgs.coreutils "readlink"} -- "$path")" in
              ${lib.escapeShellArg builtins.storeDir}/*-home-manager-files/"$directory")
                legacyLinks+=("$path")
                ;;
              *)
                errorEcho "Expected a VS Code extensions directory at '$path'."
                exit 1
                ;;
            esac
          fi
        done
        if (( ''${#legacyLinks[@]} > 0 )); then
          run rm -- "''${legacyLinks[@]}"
        fi
      ''
    );
  };
}
