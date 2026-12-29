export const appName = "nix-conf";
export const headline = "Take one module. Leave the rest.";
export const tagline =
  "A NixOS and macOS configuration in daily use. Its modules also work one at a time, in your flake.";
export const basePath = "/nix-conf";
export const siteUrl = `https://nix-forge.github.io${basePath}`;
export const repoUrl = "https://github.com/nix-forge/nix-conf";

export function pageImagePath(slugs: string[]) {
  return ["/og", ...slugs, "image.png"].join("/");
}
