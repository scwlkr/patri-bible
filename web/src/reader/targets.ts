import { parsePassagePath } from "../fixture-reader.ts";
import type { FixturePassage, FixturePassageTarget, FixtureTranslationID, SignedFixtureTranslationLibrary } from "../fixture-reader.ts";
import type { StoredReaderState } from "../reader-state.ts";
import { openReaderTargetInTranslation } from "../reader-state.ts";
import { BUNDLED_TRANSLATION_ID, invalidTarget, type ReaderState } from "./model.ts";

type URLTargetRequest =
  | { kind: "resume" }
  | { kind: "explicit"; target: FixturePassageTarget };

export function targetRequestForURL(value: string): URLTargetRequest {
  const url = new URL(value);
  if (url.pathname === "/" && !url.search && !url.hash) return { kind: "resume" };
  return { kind: "explicit", target: parsePassagePath(url.pathname) ?? invalidTarget };

}

export function stateWithPassage(state: StoredReaderState, passage: FixturePassage,
  defaultTranslationID: string = BUNDLED_TRANSLATION_ID): StoredReaderState {
  return {
    ...state,
    resume: {
      translationID: passage.translation.identity as FixtureTranslationID,
      target: { ...passage.target },
    },
  };
}

export async function openTarget(
  reader: SignedFixtureTranslationLibrary,
  translationID: FixtureTranslationID,
  target: FixturePassageTarget,
): Promise<ReaderState> {
  const opened = await openReaderTargetInTranslation(reader, translationID, target);
  if (opened.kind === "ready") return opened;
  let recoveryPassage: FixturePassage | null = null;
  try {
    recoveryPassage = reader.open({ bookID: "GEN", chapter: 1 });
  } catch {
    // The error state remains visible; verified navigation is unavailable.
  }
  return {
    kind: "unavailable",
    recoveryPassage,
    code: opened.code,
  };
}
