import { docsLlms } from "@/lib/source";

export const revalidate = false;
export const dynamicParams = false;

/** Each page as Markdown, for the copy button and for language models. */
export async function GET(
  _request: Request,
  { params }: RouteContext<"/llms.mdx/[...path]">,
) {
  const { path } = await params;
  return (
    (await docsLlms.serve(`/${path.join("/")}`)) ??
    new Response(null, { status: 404 })
  );
}

export async function generateStaticParams() {
  // llms.txt and llms-full.txt have their own routes.
  return (await docsLlms.files())
    .filter((file) => !/^\/llms(-full)?\.txt$/.test(file))
    .map((file) => ({ path: decodeURI(file).slice(1).split("/") }));
}
