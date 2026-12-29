import { readFileSync } from "node:fs";
import { join } from "node:path";
import { ImageResponse } from "next/og";
import { notFound } from "next/navigation";
import { appName, headline, tagline } from "@/lib/shared";
import { source } from "@/lib/source";

export const revalidate = false;
export const dynamicParams = false;

const logo = `data:image/svg+xml;base64,${readFileSync(join(process.cwd(), "public/logo.svg"), "base64")}`;

const font = readFileSync(
  join(
    process.cwd(),
    "node_modules/@fontsource/rubik/files/rubik-latin-600-normal.woff",
  ),
);

/** Social preview images. /og/image.png is the one of the landing page. */
export async function GET(
  _request: Request,
  { params }: RouteContext<"/og/[...slug]">,
) {
  const slugs = (await params).slug.slice(0, -1);
  const page = slugs.length > 0 ? source.getPage(slugs) : undefined;
  if (slugs.length > 0 && !page) notFound();

  return new ImageResponse(
    <div
      style={{
        width: "100%",
        fontFamily: "Rubik",
        height: "100%",
        display: "flex",
        flexDirection: "column",
        justifyContent: "space-between",
        padding: 72,
        background: "#f5b91f",
        color: "#1b1913",
        borderBottom: "14px solid #1b1913",
      }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 24 }}>
        <img src={logo} alt="" width={96} height={96} />
        <span style={{ fontSize: 38 }}>{appName}</span>
      </div>
      <div style={{ display: "flex", flexDirection: "column", gap: 24 }}>
        <span style={{ fontSize: 76, lineHeight: 1.1 }}>
          {page?.data.title ?? headline}
        </span>
        <span style={{ fontSize: 34, lineHeight: 1.4, color: "#3d3414" }}>
          {page?.data.description ?? tagline}
        </span>
      </div>
    </div>,
    {
      width: 1200,
      height: 630,
      fonts: [{ name: "Rubik", data: font, weight: 600 }],
    },
  );
}

export function generateStaticParams() {
  return [[], ...source.getPages().map((page) => page.slugs)].map((slugs) => ({
    slug: [...slugs, "image.png"],
  }));
}
