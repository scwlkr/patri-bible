import { FixtureLoadError, type FixtureSearchScope, type SignedFixtureTranslationLibrary } from "./fixture-reader.ts";

function requireVisibleEdition(library: SignedFixtureTranslationLibrary, visibleTranslationID: string): void {
  if (library.activeTranslationID !== visibleTranslationID) throw new FixtureLoadError("TRANSLATION_UNAVAILABLE");
}

export function searchVisibleReaderEdition(library: SignedFixtureTranslationLibrary, visibleTranslationID: string, query: string, scope: FixtureSearchScope) {
  requireVisibleEdition(library, visibleTranslationID);
  return library.search(query, scope);
}

export function readVisibleReaderEditionChapter(library: SignedFixtureTranslationLibrary, visibleTranslationID: string, target: { bookID: string; chapter: number }) {
  requireVisibleEdition(library, visibleTranslationID);
  if (!library.verifiedEditionChapter) throw new FixtureLoadError("TRANSLATION_UNAVAILABLE");
  return library.verifiedEditionChapter(target);
}
