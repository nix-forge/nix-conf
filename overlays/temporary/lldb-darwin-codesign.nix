{ pkgs, ... }: {
  reason = "LLDB 23 always signs its driver after linking on macOS, and nixpkgs gives the sandboxed build no codesign tool, so the link step fails.";
  upstream = "https://github.com/llvm/llvm-project/blob/llvmorg-23.1.7/lldb/tools/driver/CMakeLists.txt";
  removal = "The unmodified nixpkgs LLDB builds on aarch64-darwin.";
  reviewedSources."pkgs/development/compilers/llvm/common/lldb" =
    "879d73b97b37ee6760fd5a771907ada205b5bf19f825ff080a03018ee87f1fc3";
  inputPath = [ "nixpkgs" ];
  apply =
    package:
    package.overrideAttrs (old: {
      nativeBuildInputs = old.nativeBuildInputs ++ [ pkgs.darwin.sigtool ];
    });
}
