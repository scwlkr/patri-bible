import type { ProfileReference } from "./local-profile.ts";
import { LocalProfileError } from "./local-profile.ts";
import { decodeStoredReaderState } from "./reader-state-codec.ts";
import type { StoredReaderState } from "./reader-state.ts";
import { sameReaderMutationGuard, type ReaderMutationGuard } from "./reader-storage.ts";
import { stateByRemovingReadingPlace, stateBySettingReadingPlace } from "./reading-places.ts";

export interface ReadingPlaceIntent {
  slot: number; before: ProfileReference | null; after: ProfileReference | null; source: ReaderMutationGuard;
}
export interface ReadingPlaceUndo {
  id: string; slot: number; before: ProfileReference; after: ProfileReference | null; expectedSource: ReaderMutationGuard;
}
export const sameReadingPlaceChapter = (a: ProfileReference, b: ProfileReference) => a.translationID === b.translationID
  && a.target.bookID === b.target.bookID && a.target.chapter === b.target.chapter;

export function stateByChangingReadingPlace(state: StoredReaderState, intent: ReadingPlaceIntent, defaultTranslationID: string): StoredReaderState | null {
  if (![1, 2, 3].includes(intent.slot) || intent.after && (intent.after.target.verse !== undefined || intent.after.target.endVerse !== undefined)) {
    throw new LocalProfileError("Choose a whole chapter and a bookmark from 1 to 3. Nothing was changed.");
  }
  if (intent.before && intent.after && sameReadingPlaceChapter(intent.before, intent.after)) return null;
  if (intent.after) return stateBySettingReadingPlace(state, intent.slot, intent.after, defaultTranslationID, intent.before);
  if (intent.before) return stateByRemovingReadingPlace(state, intent.slot, intent.before, defaultTranslationID);
  return null;
}

export function advancedReadingPlaceUndo(undo: ReadingPlaceUndo | null,
  receipt: { state: StoredReaderState; before: ReaderMutationGuard | null; after: ReaderMutationGuard | null },
  knownResumeOnly: boolean): ReadingPlaceUndo | null {
  if (!undo || !knownResumeOnly || !receipt.before || !receipt.after
    || !sameReaderMutationGuard(undo.expectedSource, receipt.before)) return null;
  const previous = decodeStoredReaderState(receipt.before.raw);
  if (!previous || JSON.stringify({ ...previous, resume: receipt.state.resume }) !== JSON.stringify(receipt.state)
    || receipt.before.epoch !== receipt.after.epoch) return null;
  return { ...undo, expectedSource: structuredClone(receipt.after) };
}
