// Runs after `next build`: adds redirects from the URLs of the previous site,
// then fails if an internal link or anchor is broken, in the export or in README.md.
import {
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  writeFileSync,
} from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { basePath, siteUrl } from "../src/lib/shared.ts";

const out = fileURLToPath(new URL("../out", import.meta.url));

// The MkDocs guide, up to December 2026.
const redirects: Record<string, string> = {
  "guide/start-here": "docs",
  "guide/git": "docs/use-a-module",
  "guide/file-search": "docs/use-a-module",
  "guide/prompt": "docs/use-a-module",
  "guide/graphical-demo": "docs/use-a-module",
  "guide/public-examples": "docs/use-a-module",
  "guide/features": "docs/modules",
  "guide/runtime-features": "docs/modules",
  "guide/support": "docs/modules",
  "guide/options": "docs/reference/options",
  "guide/appearance": "docs/desktop",
  "guide/architecture": "docs/how-it-works",
  "guide/add-host": "docs/how-it-works",
  "guide/projects": "docs",
};

for (const [from, to] of Object.entries(redirects)) {
  if (!existsSync(join(out, to, "index.html"))) {
    throw new Error(`Redirect ${from} points to a missing page: ${to}`);
  }
  const url = `${basePath}/${to}/`;
  mkdirSync(dirname(join(out, from)), { recursive: true });
  writeFileSync(
    join(out, `${from}.html`),
    `<!doctype html>
<html lang="en">
<meta charset="utf-8">
<title>Moved</title>
<link rel="canonical" href="${siteUrl}/${to}/">
<script>location.replace(${JSON.stringify(url)} + location.hash)</script>
<meta http-equiv="refresh" content="0; url=${url}">
<p>This page moved to <a href="${url}">${url}</a>.</p>
</html>
`,
  );
}

const pages = readdirSync(out, { recursive: true, encoding: "utf8" }).filter(
  (file) => file.endsWith(".html"),
);
const html = new Map(
  pages.map((page) => [page, readFileSync(join(out, page), "utf8")]),
);

function isBroken(href: string, base: URL) {
  const url = new URL(href.replaceAll("&amp;", "&"), base);
  // The sites of the other NixForge projects have the same origin.
  if (/^https?:/.test(href) && !href.startsWith(`${siteUrl}/`)) return false;
  if (url.origin !== base.origin) return false;
  if (!url.pathname.startsWith(`${basePath}/`)) return true;
  const path = decodeURI(url.pathname.slice(basePath.length + 1));
  const text = html.get(
    path === "" || path.endsWith("/") ? `${path}index.html` : path,
  );
  if (text === undefined) return !existsSync(join(out, path));
  const anchor = decodeURIComponent(url.hash.slice(1));
  return anchor !== "" && !text.includes(`id="${anchor}"`);
}

const broken: string[] = [];
for (const [page, text] of html) {
  const base = new URL(page.replace(/index\.html$/, ""), `${siteUrl}/`);
  for (const [, href] of text.matchAll(/<a\b[^>]*?\shref="([^"]*)"/g)) {
    if (href !== undefined && isBroken(href, base)) {
      broken.push(`${page}: ${href}`);
    }
  }
}

const readme = readFileSync(
  fileURLToPath(new URL("../../README.md", import.meta.url)),
  "utf8",
);
for (const [href] of readme.matchAll(new RegExp(`${siteUrl}/[^)"\\s]*`, "g"))) {
  if (isBroken(href, new URL(`${siteUrl}/`))) broken.push(`README.md: ${href}`);
}

if (broken.length > 0) {
  throw new Error(`Broken links:\n${[...new Set(broken)].join("\n")}`);
}
console.log(`Checked the links of ${pages.length} pages and README.md.`);
