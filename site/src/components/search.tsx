"use client";

import { useStaticSearch } from "fumadocs-core/search/client";
import {
  SearchDialog,
  SearchDialogClose,
  SearchDialogContent,
  SearchDialogHeader,
  SearchDialogIcon,
  SearchDialogInput,
  SearchDialogList,
  SearchDialogOverlay,
} from "fumadocs-ui/components/dialog/search";
import type { SharedProps } from "fumadocs-ui/contexts/search";
import { create } from "zbsearch";
import { basePath } from "@/lib/shared";
import { tokenizer } from "@/lib/tokenizer";

/** Searches in the browser, over an index built into the site. */
export default function StaticSearchDialog(props: SharedProps) {
  const search = useStaticSearch({
    from: `${basePath}/search.json`,
    initDB: () =>
      create({ schema: { _: "string" }, components: { tokenizer } }),
  });

  return (
    <SearchDialog {...search} {...props}>
      <SearchDialogOverlay />
      <SearchDialogContent>
        <SearchDialogHeader>
          <SearchDialogIcon />
          <SearchDialogInput />
          <SearchDialogClose />
        </SearchDialogHeader>
        <SearchDialogList />
      </SearchDialogContent>
    </SearchDialog>
  );
}
