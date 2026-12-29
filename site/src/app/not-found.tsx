import type { Metadata } from "next";
import Link from "next/link";
import { SiteLayout } from "@/components/site-layout";

export const metadata: Metadata = { title: "Page not found" };

export default function NotFound() {
  return (
    <SiteLayout>
      <div className="mx-auto flex max-w-xl flex-1 flex-col justify-center gap-4 px-6 py-24">
        <h1 className="display text-4xl font-bold">
          This part is not in the box
        </h1>
        <p className="text-fd-muted-foreground">
          The page may have moved. Try the{" "}
          <Link className="link" href="/docs/modules">
            modules
          </Link>{" "}
          or the{" "}
          <Link className="link" href="/docs">
            introduction
          </Link>
          .
        </p>
      </div>
    </SiteLayout>
  );
}
