import { HomeLayout } from "fumadocs-ui/layouts/home";
import type { ReactNode } from "react";
import { baseOptions } from "@/lib/layout.shared";

/** The header of the pages outside the documentation. */
export function SiteLayout({ children }: { children: ReactNode }) {
  return (
    <HomeLayout
      {...baseOptions()}
      links={[
        { text: "Use a module", url: "/docs/use-a-module" },
        { text: "Modules", url: "/docs/modules" },
        { text: "Desktop", url: "/docs/desktop" },
        { text: "Ideas", url: "/docs/ideas" },
      ]}
    >
      {children}
    </HomeLayout>
  );
}
