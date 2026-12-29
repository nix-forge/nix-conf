import { ServerCodeBlock } from "fumadocs-ui/components/codeblock.rsc";
import Link from "next/link";
import type { ReactNode } from "react";
import { Shot } from "@/components/shot";
import { Sprue } from "@/components/sprue";
import { parts } from "@/lib/parts";
import { headline, repoUrl } from "@/lib/shared";

const band = "mx-auto w-full max-w-6xl px-5 sm:px-8";

const results = [
  ["356", "work as they are, with an unmodified nixpkgs."],
  ["40", "install unfree software, so they need allowUnfree."],
  ["6", "need one more setting, or a narrower choice."],
] as const;

const ideas = [
  [
    "Workarounds that expire",
    "Each patch records why it exists and when it can go. Update past it, and the build asks for a review.",
    "workarounds-that-expire",
  ],
  [
    "Rebuilds that know their machine",
    "Activating the laptop’s configuration on the desktop stops before activation.",
    "rebuilds-that-know-their-machine",
  ],
  [
    "Ports open to a network, not to the world",
    "The source list is part of the port. Open it twice by mistake, and the build fails.",
    "ports-open-to-a-network",
  ],
  [
    "Modules that bring what they need",
    "An exported module carries its own inputs and packages, so yours needs no overlay.",
    "modules-that-bring-what-they-need",
  ],
] as const;

const projects = [
  [
    "Wyrmhole",
    "Sends the services you choose through WireGuard, and stops them if it drops.",
    "https://nix-forge.github.io/wyrmhole/",
  ],
  [
    "nix-seal",
    "Post-quantum secrets, encrypted in Git and opened only on your machines.",
    "https://nix-forge.github.io/nix-seal/",
  ],
  [
    "nix-homelab",
    "NixOS modules for self-hosted media and home services.",
    "https://nix-forge.github.io/nix-homelab/",
  ],
  [
    "nix-config-framework",
    "Finds hosts, homes and modules by where the files are. It assembles this repository.",
    "https://nix-forge.github.io/nix-config-framework/",
  ],
  [
    "nixpkgs-personal",
    "The packages used here that nixpkgs does not have, or has in another version.",
    "https://nix-forge.github.io/nixpkgs-personal/",
  ],
] as const;

function Heading({ title, children }: { title: string; children: ReactNode }) {
  return (
    <div className="max-w-2xl">
      <h2 className="display text-3xl font-bold sm:text-4xl">{title}</h2>
      <p className="mt-4 text-lg text-fd-muted-foreground">{children}</p>
    </div>
  );
}

export default function HomePage() {
  return (
    <>
      <section className="bg-box text-plastic">
        <div
          className={`${band} grid grid-cols-[minmax(0,1fr)] items-start gap-8 pt-9 pb-10 lg:grid-cols-[minmax(0,1fr)_minmax(0,1.05fr)] lg:gap-12 lg:pt-20 lg:pb-12`}
        >
          <div className="lg:pt-6">
            <h1 className="display text-[clamp(2.5rem,11.5vw,4.25rem)] leading-[1.03] font-extrabold lg:text-[clamp(3.25rem,5vw,4.25rem)]">
              {headline.split(/(?<=\.) /).map((sentence) => (
                <span className="block" key={sentence}>
                  {sentence}{" "}
                </span>
              ))}
            </h1>
            <p className="mt-4 max-w-lg text-lg sm:mt-6 text-print sm:text-xl">
              This is a NixOS and macOS configuration in daily use. Its modules
              also work on their own: add the flake, import the one you like,
              and keep your setup as it is.
            </p>
            <div className="mt-6 flex flex-wrap sm:mt-9 gap-3">
              <Link className="button button-solid" href="/docs/use-a-module">
                Use a module
              </Link>
              <a className="button" href={repoUrl}>
                View on GitHub
              </a>
            </div>
          </div>
          <Sprue
            snippets={parts.map(({ name, code }) => (
              <ServerCodeBlock key={name} lang="nix" code={code} />
            ))}
          />
        </div>
      </section>

      <section className={`${band} py-20`}>
        <Heading title="The kit, assembled">
          The desktop runs Hyprland with a customized Noctalia shell. The dock,
          menus and windows share one glass material that a single Nix file
          defines.{" "}
          <Link className="link text-fd-foreground" href="/docs/desktop">
            Take the tour
          </Link>
          .
        </Heading>
        <div className="mt-10">
          <Shot
            name="desktop"
            alt="A NixOS desktop with a file manager, a terminal, a dock and an open control center, drawn as glass over a mountain lake at dusk."
          />
        </div>
      </section>

      <section className="border-y bg-fd-card">
        <div className={`${band} grid gap-10 py-20 lg:grid-cols-2 lg:gap-16`}>
          <Heading title="We tried every part on its own">
            Many configurations only work as a whole. So we evaluated all 402
            module outputs one at a time, each in an empty configuration. That
            shows that a module fits yours. It does not show that it runs on
            your hardware.
          </Heading>
          <dl className="divide-y border-y text-lg">
            {results.map(([count, text]) => (
              <div key={count} className="flex items-baseline gap-6 py-5">
                <dt className="display w-20 shrink-0 text-4xl font-bold tabular-nums">
                  {count}
                </dt>
                <dd className="text-fd-muted-foreground">{text}</dd>
              </div>
            ))}
          </dl>
        </div>
      </section>

      <section className={`${band} py-20`}>
        <Heading title="Or borrow only the idea">
          You may not want any of the code. These solve problems that most Nix
          configurations meet sooner or later.
        </Heading>
        <ul className="mt-10 divide-y border-y">
          {ideas.map(([title, text, anchor]) => (
            <li
              key={anchor}
              className="grid gap-1 py-5 text-lg md:grid-cols-[2fr_3fr] md:gap-8"
            >
              <Link
                className="link justify-self-start font-semibold"
                href={`/docs/ideas#${anchor}`}
              >
                {title}
              </Link>
              <p className="text-fd-muted-foreground">{text}</p>
            </li>
          ))}
        </ul>
      </section>

      <section className="bg-box text-plastic">
        <div className={`${band} py-20`}>
          <h2 className="display text-3xl font-bold sm:text-4xl">
            More kits from nix-forge
          </h2>
          <p className="mt-4 max-w-2xl text-lg text-print">
            This configuration also uses these projects. Each has its own
            repository, documentation and releases.
          </p>
          <ul className="mt-10 grid gap-x-10 gap-y-7 sm:grid-cols-2 lg:grid-cols-3">
            {projects.map(([name, text, url]) => (
              <li key={name}>
                <a
                  className="text-xl font-bold underline decoration-2 underline-offset-4"
                  href={url}
                >
                  {name}
                </a>
                <p className="mt-2 text-print">{text}</p>
              </li>
            ))}
          </ul>
          <footer className="mt-16 flex flex-wrap justify-between gap-4 border-t-2 border-plastic pt-6 text-sm">
            <p>MIT licensed.</p>
            <nav className="flex flex-wrap gap-6" aria-label="Project">
              <a href={`${repoUrl}/blob/main/CONTRIBUTING.md`}>Contributing</a>
              <a href={`${repoUrl}/blob/main/SECURITY.md`}>Security</a>
              <a href={repoUrl}>GitHub</a>
            </nav>
          </footer>
        </div>
      </section>
    </>
  );
}
