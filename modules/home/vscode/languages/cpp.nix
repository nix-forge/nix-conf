{ lib, pkgs, ... }: {
  imports = [
    ../default.nix
    ../base/native-debugger.nix
  ];
  programs.vscode.catalogExtensionIds = [
    "jeff-hykin.better-cpp-syntax"
    "ms-vscode.cmake-tools"
    "llvm-vs-code-extensions.vscode-clangd"
  ];
  programs.vscode.profiles.default = {
    userSettings = {
      "[c]" = {
        "editor.tabSize" = 2;
        "editor.defaultFormatter" = "llvm-vs-code-extensions.vscode-clangd";
      };

      "[cpp]" = {
        "editor.tabSize" = 2;
        "editor.defaultFormatter" = "llvm-vs-code-extensions.vscode-clangd";
      };

      # clangd owns completion, diagnostics and formatting. Compilation flags
      # come from the project's compile_commands.json, not a global compiler.
      "clangd.path" = lib.getExe' pkgs.clang-tools "clangd";
      "clangd.checkUpdates" = false;
      # Keep indexing responsive without occupying every core.
      "clangd.arguments" = [ "-j=4" ];

      "cmake.cmakePath" = lib.getExe pkgs.cmake;
      "cmake.ctestPath" = lib.getExe' pkgs.cmake "ctest";
      "cmake.debugConfig".type = "lldb-dap";
      "cmake.configureOnOpen" = false;
      "cmake.configureOnEdit" = false;
    };
  };
}
