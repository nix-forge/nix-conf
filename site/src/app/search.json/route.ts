import { createFromSource } from "fumadocs-core/search/server";
import { source } from "@/lib/source";
import { tokenizer } from "@/lib/tokenizer";

export const revalidate = false;

export const { staticGET: GET } = createFromSource(source, {
  tokenizer,
});
