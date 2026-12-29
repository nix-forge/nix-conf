import type { MetadataRoute } from "next";
import { siteUrl } from "@/lib/shared";
import { source } from "@/lib/source";

export const dynamic = "force-static";

export default function sitemap(): MetadataRoute.Sitemap {
  return ["", ...source.getPages().map((page) => page.url)].map((path) => ({
    url: `${siteUrl}${path}/`,
  }));
}
