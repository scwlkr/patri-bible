import type { FixtureVerse } from "../../src/corpus/types.ts";

type ScriptureDisplayBlock = NonNullable<FixtureVerse["presentation"]>["blocks"][number];

export function scriptureBlocksForDisplay(verse: FixtureVerse): ScriptureDisplayBlock[] {
  if (verse.presentation?.blocks.length) return verse.presentation.blocks;
  return [{
    style: "prose",
    level: null,
    paragraphStart: false,
    text: verse.text,
  }];
}
