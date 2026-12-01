import { FixtureLoadError, type FixtureTranslationID, type SignedFixtureReader, type SignedFixtureTranslationLibrary } from "./fixture-reader.ts";
import type { FixtureVerse } from "../../src/corpus/types.ts";

export function editionParagraphs(verses: readonly FixtureVerse[]) {
  const starts: Array<{ start_verse: number; style: "prose" | "poetry" | "list" | null }> = [];
  for (const verse of verses) {
    const marker = verse.presentation?.blocks.find((block) => block.paragraphStart);
    if (marker || starts.length === 0) starts.push({ start_verse: verse.number, style: marker?.style ?? null });
  }
  return starts.map((start, index) => ({ ...start,
    end_verse: starts[index + 1]?.start_verse !== undefined ? starts[index + 1]!.start_verse - 1 : verses.at(-1)!.number }));
}

export async function createApprovedTranslationLibrary<T extends FixtureTranslationID>(
  translations: ReadonlyArray<{ id: T; name: string }>,
  releases: ReadonlyMap<string, string>,
  load: (id: T) => Promise<SignedFixtureReader>,
  resetLibrary?: () => Promise<SignedFixtureReader>,
): Promise<SignedFixtureTranslationLibrary> {
  let generation = 0;
  const initial = translations.find((m) => m.id === "kjv-1769");
  if (!initial) throw new FixtureLoadError("TRANSLATION_SET_MISMATCH");
  let activeID: T = initial.id;
  let active = await load(activeID);
  let kjv = active;
  const chapter = (reader: SignedFixtureReader, id: string, target: { bookID: string; chapter: number }) => {
    const passage = reader.open(target);
    const artifactReleaseDigest = releases.get(id);
    if (!artifactReleaseDigest) throw new FixtureLoadError("TRANSLATION_SET_MISMATCH");
    return { bookID: passage.target.bookID, bookName: passage.navigation.currentBook.name,
      chapter: passage.target.chapter, corpusVersion: passage.corpusVersion, artifactReleaseDigest,
      rightsNotice: passage.translation.rightsNotice, verses: passage.verses.map(({ number, text }) => ({ number, text })),
      editionParagraphs: editionParagraphs(passage.verses) };
  };
  return {
    get activeTranslationID() { return activeID; },
    get activeManifestDigest() { return active.open({ bookID: "GEN", chapter: 1, verse: 1 }).manifest.digest; },
    availableTranslations: translations,
    open(target) { return active.open(target); },
    search(query, scope) { return active.search(query, scope); },
    verifiedKJVChapter(target) { return chapter(kjv, "kjv-1769", target); },
    verifiedEditionChapter(target) { return chapter(active, activeID, target); },
    cancelPendingSelection() { generation += 1; },
    async select(id, target = { bookID: "GEN", chapter: 1, verse: 1 }) {
      const selected = translations.find((m) => m.id === id);
      if (!selected) throw new FixtureLoadError("TRANSLATION_UNAVAILABLE");
      const intent = ++generation;
      if (id === activeID) return active.open(target);
      const next = await load(selected.id);
      if (intent !== generation) throw new FixtureLoadError("TRANSLATION_SELECTION_SUPERSEDED");
      const passage = next.open(target);
      active = next; activeID = selected.id;
      return passage;
    },
    async eraseAllLocalData(target = { bookID: "GEN", chapter: 1, verse: 1 }) {
      const intent = ++generation;
      const reset = await (resetLibrary ? resetLibrary() : load(initial.id));
      if (intent !== generation) throw new FixtureLoadError("TRANSLATION_SELECTION_SUPERSEDED");
      const passage = reset.open(target);
      active = reset; kjv = reset; activeID = initial.id;
      return passage;
    },
    async applySignedLifecyclePlan() { throw new FixtureLoadError("CORPUS_LIFECYCLE_UNAVAILABLE"); },
    trustState() { return { status: "trusted", keyID: "patribible-corpus-release-p256-v1", blockedActions: [], reviewedRotationEvidenceDigests: [] }; },
    authorizeCorpusLifecycleAction() { throw new FixtureLoadError("CORPUS_LIFECYCLE_UNAVAILABLE"); },
    lifecycleEvidence() { return []; },
  };
}
