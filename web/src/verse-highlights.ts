import type { FixturePassage } from "./fixture-reader.ts";
import type { StoredReaderState } from "./reader-state.ts";
import { defaultLocalProfile, exportLocalProfile, isProfileReference, LocalProfileError, profileReferenceKey, serializeLocalProfile, type ProfileHighlight, type ProfileReference } from "./local-profile.ts";

export type HighlightColor = ProfileHighlight["color"];
export const HIGHLIGHT_COLORS: readonly HighlightColor[] = ["yellow", "green", "blue", "pink", "purple"];
export const highlightColorName = (color: HighlightColor) => color[0]!.toUpperCase() + color.slice(1);

export function highlightReferencesForSelection(passage: FixturePassage, selected: readonly number[]): ProfileReference[] {
  const visible = new Set(passage.verses.map(({ number }) => number));
  if (!selected.length || selected.some((number) => !visible.has(number))) {
    throw new LocalProfileError("Select verses in the current passage to highlight.");
  }
  return [...new Set(selected)].sort((a, b) => a - b).map((verse) => ({
    translationID: passage.translation.identity,
    target: { bookID: passage.target.bookID, chapter: passage.target.chapter, verse },
  }));
}

export function stateBySettingVerseHighlights(state: StoredReaderState, references: readonly ProfileReference[], color: HighlightColor | null, defaultTranslationID: string): StoredReaderState {
  if (!references.length || references.some((reference) => !isProfileReference(reference)
    || reference.target.verse === undefined || reference.target.endVerse !== undefined)) {
    throw new LocalProfileError("Select valid individual verse references to highlight.");
  }
  if (color !== null && !HIGHLIGHT_COLORS.includes(color)) throw new LocalProfileError("Choose a supported highlight color.");
  const profile = state.profile ?? defaultLocalProfile();
  const highlights = new Map(profile.highlights.map((highlight) => [profileReferenceKey(highlight.reference), highlight]));
  for (const reference of references) {
    if (color === null) highlights.delete(profileReferenceKey(reference));
    else highlights.set(profileReferenceKey(reference), { reference, color });
  }
  const next = { ...state, profile: { ...profile, highlights: [...highlights.values()] } };
  // Keep every successful personal mutation portable and leave the old state
  // intact if the complete profile would exceed its record or UTF-8 limits.
  serializeLocalProfile(exportLocalProfile(next, defaultTranslationID));
  return next;
}

export function highlightedPassagesByColor(highlights: readonly ProfileHighlight[]): Array<{ color: HighlightColor; references: ProfileReference[] }> {
  return HIGHLIGHT_COLORS.map((color) => {
    const verses = highlights.filter((highlight) => highlight.color === color).map(({ reference }) => reference)
      .sort((a, b) => a.translationID.localeCompare(b.translationID) || a.target.bookID.localeCompare(b.target.bookID)
        || a.target.chapter - b.target.chapter || a.target.verse! - b.target.verse!);
    const references: ProfileReference[] = [];
    for (const reference of verses) {
      const previous = references.at(-1);
      if (previous && previous.translationID === reference.translationID && previous.target.bookID === reference.target.bookID
        && previous.target.chapter === reference.target.chapter && (previous.target.endVerse ?? previous.target.verse)! + 1 === reference.target.verse) {
        previous.target.endVerse = reference.target.verse;
      } else references.push({ ...reference, target: { ...reference.target } });
    }
    return { color, references };
  });
}

export function profileReferenceLabel(reference: ProfileReference): string {
  const { target } = reference;
  const verses = target.verse === undefined ? "" : `:${target.verse}${target.endVerse === undefined ? "" : `–${target.endVerse}`}`;
  return `${target.bookID} ${target.chapter}${verses} · ${reference.translationID}`;
}

export function selectionHighlightColor(references: readonly ProfileReference[], highlights: readonly ProfileHighlight[]): HighlightColor | "mixed" | null {
  const colors = new Map(highlights.map((highlight) => [profileReferenceKey(highlight.reference), highlight.color]));
  const selected = new Set(references.map((reference) => colors.get(profileReferenceKey(reference)) ?? null));
  return selected.size === 1 ? [...selected][0]! : "mixed";
}
