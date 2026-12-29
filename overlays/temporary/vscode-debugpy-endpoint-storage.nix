_: {
  reason = "Debugpy tries to create its no-config debugging endpoints inside the immutable extension directory, which aborts extension activation.";
  upstream = "https://github.com/microsoft/vscode-python-debugger/blob/main/src/extension/noConfigDebugInit.ts";
  removal = "Debugpy writes runtime endpoint files outside the extension installation and activates from a read-only package.";
  reviewedSources = {
    "pkgs/applications/editors/vscode/extensions/ms-python.debugpy" =
      "abb75aefd022a5fc70a0523013b91df5371df5f8d644d2e8fcd321d6dc6fb3d5";
  };
  inputPath = [ "nixpkgs" ];
  affectedVersions = {
    from = "2026.6.0";
    until = "2026.6.1";
  };
  apply =
    package:
    package.overrideAttrs (old: {
      postInstall = (old.postInstall or "") + ''
        # Keep bundled scripts and libraries under extensionPath. The endpoint
        # directory belongs to VS Code's writable per-extension storage.
        substituteInPlace "$out/share/vscode/extensions/ms-python.debugpy/dist/extension.js" \
          --replace-fail \
            'registerNoConfigDebug)(e.environmentVariableCollection,e.extensionPath)' \
            'registerNoConfigDebug)(e.environmentVariableCollection,e.extensionPath,e.globalStorageUri.fsPath)' \
          --replace-fail \
            'registerNoConfigDebug=async function(e,t){const n=e,f=o.join(t,".noConfigDebugAdapterEndpoints")' \
            'registerNoConfigDebug=async function(e,t,storagePath){const n=e,f=o.join(storagePath,".noConfigDebugAdapterEndpoints")'
      '';
    });
}
