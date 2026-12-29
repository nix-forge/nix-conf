import type { Metadata } from "next";
import "@fontsource-variable/rubik/wght.css";
import "@fontsource-variable/jetbrains-mono/wght.css";
import { Provider } from "@/components/provider";
import {
  appName,
  basePath,
  pageImagePath,
  siteUrl,
  tagline,
} from "@/lib/shared";
import "./global.css";

export const metadata: Metadata = {
  metadataBase: new URL(`${siteUrl}/`),
  title: {
    default: `${appName}: NixOS and macOS modules you can use one at a time`,
    template: `%s | ${appName}`,
  },
  description: tagline,
  icons: `${basePath}/logo.svg`,
  openGraph: { siteName: appName, type: "website", images: pageImagePath([]) },
  twitter: { card: "summary_large_image" },
};

export default function Layout({ children }: LayoutProps<"/">) {
  return (
    <html lang="en" suppressHydrationWarning>
      <body className="flex min-h-screen flex-col">
        <Provider>{children}</Provider>
      </body>
    </html>
  );
}
