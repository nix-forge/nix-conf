// Writes the two reference pages from site/data, which the flake output
// `docs-data` makes from the evaluated modules. Git ignores the pages.
import {
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  writeFileSync,
} from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { repoUrl } from "../src/lib/shared.ts";

const site = fileURLToPath(new URL("..", import.meta.url));
const modulesRoot = fileURLToPath(new URL("../../modules", import.meta.url));

function readData(name: string) {
  return JSON.parse(readFileSync(join(site, "data", name), "utf8"));
}

function writePage(
  name: string,
  title: string,
  description: string,
  editPath: string,
  body: string,
) {
  const directory = join(site, "content/docs/reference");
  mkdirSync(directory, { recursive: true });
  const header = Object.entries({ title, description, editPath }).map(
    ([key, value]) => `${key}: ${JSON.stringify(value)}`,
  );
  writeFileSync(
    join(directory, name),
    ["---", ...header, "---", "", body, ""].join("\n"),
  );
}

// --- All modules -----------------------------------------------------------

type Classes = "home" | "nixos" | "darwin";
const labels: Record<Classes, string> = {
  home: "Home Manager",
  nixos: "NixOS",
  darwin: "macOS",
};
const exported: Record<Classes, string[]> = readData("modules.json");

/** The rule of nix-config-framework: the path below the class, joined by hyphens. */
function sourcesBelow(
  directory: string,
  prefix: string[] = [],
): [string, string][] {
  return readdirSync(join(modulesRoot, directory, ...prefix), {
    withFileTypes: true,
  }).flatMap((entry): [string, string][] => {
    if (entry.name.startsWith(".") || entry.name === "archive") return [];
    const segments = [...prefix, entry.name.replace(/\.nix$/, "")];
    const source = ["modules", directory, ...prefix, entry.name].join("/");
    if (entry.isDirectory()) {
      return [
        [segments.join("-"), source],
        ...sourcesBelow(directory, segments),
      ];
    }
    return entry.name.endsWith(".nix") && entry.name !== "default.nix"
      ? [[segments.join("-"), source]]
      : [];
  });
}

const shared = new Map(sourcesBelow("shared"));
const rows = new Map<string, Map<Classes, string>>();
for (const kind of Object.keys(labels) as Classes[]) {
  const own = new Map(sourcesBelow(kind));
  for (const name of exported[kind]) {
    // Small per-application pieces of the theme. Selecting `stylix` includes them.
    if (name.startsWith("stylix-targets-")) continue;
    const source = own.get(name) ?? shared.get(name);
    if (!source)
      throw new Error(`No source found for the ${kind} module ${name}`);
    const row = rows.get(name) ?? new Map<Classes, string>();
    rows.set(name, row.set(kind, source));
  }
}

const groups = new Map<string, string[]>();
for (const name of [...rows.keys()].sort()) {
  const area = name.split("-")[0]!;
  const siblings = [...rows.keys()].filter(
    (other) => other.split("-")[0] === area,
  ).length;
  const group = siblings > 1 ? area : "single modules";
  const links = [...rows.get(name)!].map(
    ([kind, source]) => `[${labels[kind]}](${repoUrl}/blob/main/${source})`,
  );
  groups.set(group, [
    ...(groups.get(group) ?? []),
    `| \`${name}\` | ${links.join(", ")} |`,
  ]);
}
const single = groups.get("single modules") ?? [];
groups.delete("single modules");

writePage(
  "all-modules.md",
  "All modules",
  "Every exported module, with links to its source.",
  "modules",
  [
    "Generated from the flake outputs. Import a module from `homeModules` (Home Manager),\n`nixosModules` (NixOS) or `darwinModules` (macOS). [Modules](../modules.md) describes the best\nones to start with.",
    ...[...groups, ["Single modules", single] as const].map(
      ([group, lines]) =>
        `## ${group}\n\n| Module | Source |\n| --- | --- |\n${lines.join("\n")}`,
    ),
  ].join("\n\n"),
);

// --- Options ---------------------------------------------------------------

type Text = { _type: string; text: string };
type Option = {
  default?: Text;
  description: string;
  example?: Text;
  readOnly: boolean;
  type: string;
};
const options: Record<string, Option> = readData("options.json");
const features: { name: string; path: string; module: string }[] =
  readData("features.json");

const code = (text: string) =>
  text.includes("`") ? `\`\` ${text} \`\`` : `\`${text}\``;

function renderValue(value: Text) {
  if (value._type === "literalMD") return value.text;
  return value.text.includes("\n")
    ? `\n\n\`\`\`nix\n${value.text.trim()}\n\`\`\`\n`
    : code(value.text);
}

function renderOption(prefix: string, name: string, option: Option) {
  const facts = [`**Type:** ${code(option.type)}`];
  if (option.default) facts.push(`**Default:** ${renderValue(option.default)}`);
  if (option.example) facts.push(`**Example:** ${renderValue(option.example)}`);
  const id = name.replaceAll(/[^A-Za-z0-9]+/g, "-").replace(/-$/, "");
  return [
    `### \`${name.slice(prefix.length + 1) || name}\` [#${id}]`,
    option.description.trim(),
    ...facts,
  ].join("\n\n");
}

const sections = features.map(({ name, path, module }) => {
  const names = Object.keys(options).filter((option) =>
    option.startsWith(`${path}.`),
  );
  if (names.length === 0) throw new Error(`No options found below ${path}`);
  return [
    `## ${name}`,
    `Module \`${module}\`, options below \`${path}\`.`,
    ...names.map((option) => renderOption(path, option, options[option]!)),
  ].join("\n\n");
});

writePage(
  "options.md",
  "Options",
  "The options that the featured modules add.",
  "flake/feature-catalog.nix",
  [
    "Generated from the module source. Modules that only set existing NixOS, nix-darwin or Home\nManager options, such as `dev-git`, are not listed: look at their source instead.",
    ...sections,
  ].join("\n\n"),
);

if (!existsSync(join(site, "public/logo.svg")))
  throw new Error("Missing site/public/logo.svg");
