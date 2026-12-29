import type { Tokenizer } from "zbsearch";

/**
 * Splits at every sign, so that "zram" finds `hardware-zram` and "enable" finds
 * `system.activationSafety.enable`. The index and the browser must both use it.
 */
export const tokenizer: Tokenizer = {
  language: "english",
  normalizationCache: new Map(),
  tokenize: (text) => [
    ...new Set(
      String(text)
        .toLowerCase()
        .match(/[\p{L}\p{N}]+/gu),
    ),
  ],
};
