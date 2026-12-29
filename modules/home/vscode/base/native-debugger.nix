{ lib, pkgs, ... }: {
  imports = [ ../catalog.nix ];
  programs.vscode.catalogExtensionIds = [ "llvm-vs-code-extensions.lldb-dap" ];
  programs.vscode.profiles.default = {
    userSettings."lldb-dap.executable-path" = lib.mkDefault (lib.getExe' pkgs.lldb "lldb-dap");
  };
}
