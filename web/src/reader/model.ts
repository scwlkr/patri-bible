import { type FixturePassage, type FixturePassageTarget, type FixtureTranslationID } from "../fixture-reader.ts";

export type ReaderState =
  | { kind: "loading" }
  | { kind: "ready"; passage: FixturePassage }
  | { kind: "unavailable"; code: string; recoveryPassage: FixturePassage | null };

export type TranslationSwitchState =
  | { kind: "idle" }
  | { kind: "loading"; translationID: FixtureTranslationID }
  | { kind: "failed"; translationID: FixtureTranslationID; code: string };

export const defaultTarget: FixturePassageTarget = { bookID: "GEN", chapter: 1, verse: 1 };
export const invalidTarget: FixturePassageTarget = { bookID: "", chapter: 0 };
export const WEB_TRANSLATIONS = [{ id: "kjv-1769", name: "King James Version" }] as const;
export const TRANSLATION_SHORT_NAMES: Record<FixtureTranslationID, string> = {
  "fixture-66": "Fixture",
  "web-fixture": "WEB fixture",
  "bsb-fixture": "BSB fixture",
  "kjv-1769": "KJV",
  "webp-2020": "WEB",
  "bsb-third-printing": "BSB",
  "dra-1899": "DRA",
  "asv-1901": "ASV",
  "fbv-ebible-20260808": "FBV",
  "net-engnet2016eb": "NET",
};
export const FIXTURE_COMPACT_TRANSLATION_NAMES: Partial<Record<FixtureTranslationID, string>> = {
  "fixture-66": "FXT",
  "web-fixture": "WEB",
  "bsb-fixture": "BSB",
};
export const BUNDLED_TRANSLATION_ID: FixtureTranslationID = "kjv-1769";
