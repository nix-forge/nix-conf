import { createMDX } from "fumadocs-mdx/next";

/** @type {import('next').NextConfig} */
const config = {
  output: "export",
  // GitHub Pages serves the project under this path. src/lib/shared.ts repeats it.
  basePath: "/nix-conf",
  trailingSlash: true,
  reactStrictMode: true,
};

export default createMDX()(config);
