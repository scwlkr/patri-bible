import { canonProfile, type CanonID } from "../../src/corpus/canon-profiles.ts";

import { type SignedCorpusManifestStatus, type VerificationCode } from "../../src/corpus/verifier.ts";

import { searchLexicalTokens, searchTokensMatch } from "../../src/corpus/search-lexicon.ts";

import type { FixtureVerse, ProductionCandidateBinding, ReleaseManifestPayload, ScriptureCorpus, SearchIndex } from "../../src/corpus/types.ts";

export interface FixturePassageTarget {
  bookID: string;
  chapter: number;
  verse?: number;
  endVerse?: number;
}

export type FixtureTranslationID =
  | "fixture-66" | "web-fixture" | "bsb-fixture"
  | "kjv-1769" | "webp-2020" | "bsb-third-printing" | "dra-1899" | "asv-1901" | "fbv-ebible-20260808" | "net-engnet2016eb";

export interface FixtureTranslationOption {
  id: FixtureTranslationID;
  name: string;
}

type FixtureLoadCode = Exclude<VerificationCode, "ACCEPTED">
  | "DELIVERY_FAILED"
  | "PASSAGE_TARGET_INVALID"
  | "PASSAGE_TARGET_EXCLUDED"
  | "PASSAGE_TARGET_STALE"
  | "SEARCH_QUERY_INVALID"
  | "SEARCH_SCOPE_INVALID"
  | "TRANSLATION_UNAVAILABLE"
  | "TRANSLATION_SELECTION_SUPERSEDED"
  | "TRANSLATION_IDENTITY_MISMATCH"
  | "CORPUS_WITHDRAWN"
  | "TRUST_KEY_COMPROMISED"
  | "TRUST_ROTATION_INVALID"
  | "ROLLBACK_NOT_APPROVED"
  | "CORPUS_VERSION_REUSE_PROHIBITED"
  | "STATUS_EVIDENCE_REWRITE_PROHIBITED"
  | "CORPUS_LIFECYCLE_UNAVAILABLE"
  | "TRANSLATION_SET_MISMATCH"
  | "APPROVAL_REQUIRED"
  | "APPROVAL_STRUCTURE_INVALID"
  | "APPROVAL_BINDING_MISMATCH"
  | "APPROVED_CORPUS_BINDING_INVALID";

export class FixtureLoadError extends Error {
  readonly code: FixtureLoadCode;

  constructor(code: FixtureLoadCode) {
    super(code);
    this.name = "FixtureLoadError";
    this.code = code;
  }
}

export interface FixturePassage {
  target: FixturePassageTarget;
  reference: string;
  accessibleLocation: string;
  verses: FixtureVerse[];
  translation: {
    name: string;
    edition: string;
    identity: string;
    rightsNotice: string;
    requiredNotice: string;
    officialSource: string;
    sourceDate: string;
  };
  canonID: CanonID;
  corpusVersion: string;
  corpusDigest: string;
  manifest: FixtureManifestIdentity;
  integrity: "Verified signed fixture" | "Verified approved corpus";
  route: string;
  navigation: FixtureNavigation;
}

export interface FixtureManifestIdentity {
  schemaVersion: ReleaseManifestPayload["schemaVersion"];
  id: string;
  digest: string;
  sourceSnapshotDigest: string;
  corpusVersion: string;
  corpusDigest: string;
  canonDigest: string;
  packageDigest: string;
  indexDigest: string;
  compatibility: ReleaseManifestPayload["compatibility"];
  status: "approved";
  candidateBinding?: ProductionCandidateBinding;
}

export interface FixtureBookNavigation {
  id: string;
  name: string;
  chapters: Array<{ number: number; verses: number[] }>;
}

export interface FixtureNavigation {
  testaments: Array<{
    id: "old" | "new";
    name: "Old Testament" | "New Testament";
    books: FixtureBookNavigation[];
  }>;
  currentBook: FixtureBookNavigation;
  previousChapter: FixturePassageTarget | null;
  nextChapter: FixturePassageTarget | null;
}

export interface FixtureSearchScope {
  testament?: "old" | "new";
  bookID?: string;
}

export interface FixtureSearchHit {
  target: FixturePassageTarget;
  reference: string;
  excerpt: string;
}

export interface SignedFixtureReader {
  open(target?: FixturePassageTarget): FixturePassage;
  search(query: string, scope?: FixtureSearchScope): FixtureSearchHit[];
}

export interface SignedFixtureTranslationLibrary {
  readonly retentionAvailable?: boolean;
  readonly activeTranslationID: FixtureTranslationID;
  readonly activeManifestDigest: string;
  readonly availableTranslations: readonly FixtureTranslationOption[];
  open(target?: FixturePassageTarget): FixturePassage;
  search(query: string, scope?: FixtureSearchScope): FixtureSearchHit[];
  verifiedKJVChapter?(target: Pick<FixturePassageTarget, "bookID" | "chapter">): VerifiedKJVChapter;
  verifiedEditionChapter?(target: Pick<FixturePassageTarget, "bookID" | "chapter">): VerifiedKJVChapter;
  cancelPendingSelection(): void;
  select(
    translationID: FixtureTranslationID,
    target?: FixturePassageTarget,
  ): Promise<FixturePassage>;
  applySignedLifecyclePlan(
    artifact: Uint8Array,
    target?: FixturePassageTarget,
  ): Promise<void>;
  eraseAllLocalData(target?: FixturePassageTarget): Promise<FixturePassage>;
  trustState(): FixtureCorpusTrustState;
  authorizeCorpusLifecycleAction(action: "signing" | "promotion" | "activation"): void;
  lifecycleEvidence(): readonly FixtureLifecycleLedgerEntry[];
}

export interface VerifiedKJVChapter {
  bookID: string;
  bookName: string;
  chapter: number;
  corpusVersion: string;
  artifactReleaseDigest: string;
  rightsNotice: string;
  verses: ReadonlyArray<{ number: number; text: string }>;
  editionParagraphs: ReadonlyArray<{
    start_verse: number;
    end_verse: number;
    style: "prose" | "poetry" | "list" | null;
  }>;
}

export interface ReviewedFixtureTrustKeyRotation {
  readonly schemaVersion: "patribible.reviewed-trust-key-rotation.v1";
  readonly compromisedKeyID: string;
  readonly replacementKeyID: string;
  readonly replacementPublicKeyPEM: string;
  readonly scriptureReviewEvidenceDigest: string;
  readonly releaseApprovalEvidenceDigest: string;
  readonly evidenceDigest: string;
}

export interface FixtureLifecycleLedgerEntry {
  readonly sequence: number;
  readonly previousHash: string;
  readonly kind: "genesis" | "authorization" | "activation" | "removal" | "status"
    | "rollback" | "compromise" | "rejectedReplay" | "rotation";
  readonly recordHash: string;
  readonly authentication: string;
  readonly event: FixtureLifecycleEvent;
}

export interface FixtureCorpusTrustState {
  status: "trusted" | "compromised";
  keyID: string;
  blockedActions: readonly ["signing", "promotion", "activation"] | readonly [];
  reviewedRotationEvidenceDigests: readonly string[];
}

export interface FixtureLifecycleAuthorizationReference {
  authorizationDigest: string;
  sequence: number;
  operationIndex: number;
}

export interface FixtureLifecycleReleaseIdentity {
  translationID: FixtureTranslationID;
  manifestPath: string;
  packagePath: string;
  expectedManifestDigest: string;
  signingKeyID: string;
  corpusIdentityDigest: string;
  manifest: FixtureManifestIdentity;
}

export type FixtureLifecycleEvent =
  | {
      kind: "genesis";
      trustedKeyID: string;
      publicKeyDigest: string;
      buildEpoch: number;
      buildAnchorDigest: string;
      authorizationSequence: number;
    }
  | {
      kind: "authorization";
      artifact: string;
      authorizationDigest: string;
      sequence: number;
      previousAuthorizationDigest: string;
    }
  | {
      kind: "activation";
      reason: "initial" | "selection" | "replacement" | "rollback" | "reset";
      prior: FixtureLifecycleReleaseIdentity | null;
      next: FixtureLifecycleReleaseIdentity;
      authorization: FixtureLifecycleAuthorizationReference | null;
    }
  | { kind: "removal"; prior: FixtureLifecycleReleaseIdentity }
  | {
      kind: "status";
      evidence: string;
      artifactDigest: string;
      status: SignedCorpusManifestStatus;
      sourcePath: string;
      authorization: FixtureLifecycleAuthorizationReference;
    }
  | {
      kind: "rejectedReplay";
      evidence: string;
      artifactDigest: string;
      status: SignedCorpusManifestStatus;
      sourcePath: string;
      authorization: FixtureLifecycleAuthorizationReference;
    }
  | {
      kind: "rollback";
      translationID: FixtureTranslationID;
      fromManifestDigest: string;
      toManifestDigest: string;
      authorization: FixtureLifecycleAuthorizationReference;
    }
  | {
      kind: "compromise";
      compromisedKeyID: string;
      authorization: FixtureLifecycleAuthorizationReference;
    }
  | {
      kind: "rotation";
      artifact: string;
      artifactDigest: string;
      rotation: ReviewedFixtureTrustKeyRotation;
      sourcePath: string;
      authorization: FixtureLifecycleAuthorizationReference;
    };

function isCanonicalPassageTarget(target: FixturePassageTarget): boolean {
  return /^[A-Z0-9]{3}$/.test(target.bookID)
    && Number.isInteger(target.chapter)
    && target.chapter > 0
    && (target.verse === undefined || (Number.isInteger(target.verse) && target.verse > 0))
    && (target.endVerse === undefined || (
      target.verse !== undefined
      && Number.isInteger(target.endVerse)
      && target.endVerse >= target.verse
    ));
}

export function passagePath(target: FixturePassageTarget): string {
  if (!isCanonicalPassageTarget(target)) throw new FixtureLoadError("PASSAGE_TARGET_INVALID");
  const chapterPath = `/${target.bookID}/${target.chapter}`;
  if (target.verse === undefined) return chapterPath;
  return target.endVerse === undefined
    ? `${chapterPath}/${target.verse}`
    : `${chapterPath}/${target.verse}-${target.endVerse}`;
}

export function parsePassagePath(path: string): FixturePassageTarget | null {
  const match = /^\/([A-Z0-9]{3})\/([1-9]\d*)(?:\/([1-9]\d*)(?:-([1-9]\d*))?)?$/.exec(path);
  if (!match) return null;
  const target: FixturePassageTarget = {
    bookID: match[1]!,
    chapter: Number(match[2]),
  };
  if (match[3] !== undefined) target.verse = Number(match[3]);
  if (match[4] !== undefined) target.endVerse = Number(match[4]);
  return isCanonicalPassageTarget(target) ? target : null;
}

function navigationFor(corpus: ScriptureCorpus, bookIndex: number, chapterIndex: number): FixtureNavigation {
  const books = corpus.books.map((book) => ({
    id: book.id,
    name: book.name,
    chapters: book.chapters.map((chapter) => ({
      number: chapter.number,
      verses: chapter.verses.map(({ number }) => number),
    })),
  }));
  const chapterTargets = corpus.books.flatMap((book) => (
    book.chapters.map(({ number }) => ({ bookID: book.id, chapter: number }))
  ));
  const currentChapterIndex = chapterTargets.findIndex((target) => (
    target.bookID === corpus.books[bookIndex]!.id
      && target.chapter === corpus.books[bookIndex]!.chapters[chapterIndex]!.number
  ));
  return {
    testaments: [
      { id: "old", name: "Old Testament", books: books.slice(0, canonProfile(corpus.canon.id)!.oldTestamentCount) },
      { id: "new", name: "New Testament", books: books.slice(canonProfile(corpus.canon.id)!.oldTestamentCount) },
    ],
    currentBook: books[bookIndex]!,
    previousChapter: chapterTargets[currentChapterIndex - 1] ?? null,
    nextChapter: chapterTargets[currentChapterIndex + 1] ?? null,
  };
}

export function openPassage(
  corpus: ScriptureCorpus,
  manifest: FixtureManifestIdentity,
  target: FixturePassageTarget,
  integrity: FixturePassage["integrity"] = "Verified signed fixture",
): FixturePassage {
  if (!isCanonicalPassageTarget(target)) throw new FixtureLoadError("PASSAGE_TARGET_INVALID");
  if (!corpus.canon.bookIds.includes(target.bookID)) {
    throw new FixtureLoadError("PASSAGE_TARGET_EXCLUDED");
  }
  const bookIndex = corpus.books.findIndex(({ id }) => id === target.bookID);
  const book = corpus.books[bookIndex];
  const chapterIndex = book?.chapters.findIndex(({ number }) => number === target.chapter) ?? -1;
  const chapter = book?.chapters[chapterIndex];
  if (!book || !chapter) throw new FixtureLoadError("PASSAGE_TARGET_STALE");

  const firstVerse = target.verse;
  const lastVerse = target.endVerse ?? firstVerse;
  const verses = firstVerse === undefined
    ? chapter.verses
    : chapter.verses.filter(({ number }) => number >= firstVerse && number <= lastVerse!);
  if (
    verses.length === 0
    || (firstVerse !== undefined && verses[0]?.number !== firstVerse)
    || (lastVerse !== undefined && verses.at(-1)?.number !== lastVerse)
  ) {
    throw new FixtureLoadError("PASSAGE_TARGET_STALE");
  }

  const verseReference = firstVerse === undefined
    ? ""
    : target.endVerse === undefined ? `:${firstVerse}` : `:${firstVerse}\u2013${target.endVerse}`;
  const accessibleRange = firstVerse === undefined
    ? ""
    : target.endVerse === undefined
      ? `, verse ${firstVerse}`
      : `, verses ${firstVerse} through ${target.endVerse}`;
  return {
    target: { ...target },
    reference: `${book.name} ${target.chapter}${verseReference}`,
    accessibleLocation: `${book.name}, chapter ${target.chapter}${accessibleRange}`,
    verses: verses.map(({ number, text, presentation }) => ({
      number,
      text,
      ...(presentation ? {
        presentation: {
          ...presentation,
          blocks: presentation.blocks.map((block) => ({ ...block })),
          headings: presentation.headings.map((heading) => ({ ...heading })),
          footnotes: presentation.footnotes.map((footnote) => ({ ...footnote })),
        },
      } : {}),
    })),
    translation: {
      name: corpus.translation.name,
      edition: corpus.translation.edition,
      identity: corpus.translation.id,
      rightsNotice: corpus.translation.rightsNotice,
      requiredNotice: corpus.translation.requiredNotice,
      officialSource: corpus.translation.officialSource,
      sourceDate: corpus.translation.sourceDate,
    },
    canonID: corpus.canon.id,
    corpusVersion: corpus.corpusVersion,
    corpusDigest: manifest.corpusDigest,
    manifest: {
      ...manifest,
      compatibility: { ...manifest.compatibility },
    },
    integrity,
    route: passagePath(target),
    navigation: navigationFor(corpus, bookIndex, chapterIndex),
  };
}

interface ParsedSearchQuery {
  tokens: string[];
  phrase: boolean;
}

function parseSearchQuery(query: string): ParsedSearchQuery {
  const trimmed = query.trim();
  if (!trimmed) throw new FixtureLoadError("SEARCH_QUERY_INVALID");

  const startsWithQuote = /^["“”]/u.test(trimmed);
  const endsWithQuote = /["“”]$/u.test(trimmed);
  let searchable = trimmed;
  let phrase = false;
  if (startsWithQuote || endsWithQuote) {
    const straightQuoted = trimmed.startsWith("\"") && trimmed.endsWith("\"");
    const curlyQuoted = trimmed.startsWith("“") && trimmed.endsWith("”");
    if ((!straightQuoted && !curlyQuoted) || trimmed.length < 2) {
      throw new FixtureLoadError("SEARCH_QUERY_INVALID");
    }
    searchable = trimmed.slice(1, -1);
    if (/["“”]/u.test(searchable)) throw new FixtureLoadError("SEARCH_QUERY_INVALID");
    phrase = true;
  } else if (/["“”]/u.test(trimmed)) {
    throw new FixtureLoadError("SEARCH_QUERY_INVALID");
  }

  const tokens = searchLexicalTokens(searchable);
  if (tokens.length === 0) throw new FixtureLoadError("SEARCH_QUERY_INVALID");
  return { tokens, phrase };
}

export function searchCorpus(
  corpus: ScriptureCorpus,
  index: SearchIndex,
  query: string,
  scope: FixtureSearchScope = {},
): FixtureSearchHit[] {
  const parsed = parseSearchQuery(query);
  const scopedBookIDs = searchScopeBookIDs(corpus, scope);

  let matchingReferences = new Set(index.postings[parsed.tokens[0]!] ?? []);
  for (const token of parsed.tokens.slice(1)) {
    const postings = new Set(index.postings[token] ?? []);
    matchingReferences = new Set([...matchingReferences].filter((reference) => postings.has(reference)));
  }

  return collectSearchHits(corpus, scopedBookIDs, parsed, matchingReferences);
}

function searchScopeBookIDs(
  corpus: ScriptureCorpus,
  scope: FixtureSearchScope,
): Set<string> {
  if (scope.testament !== undefined && scope.bookID !== undefined) {
    throw new FixtureLoadError("SEARCH_SCOPE_INVALID");
  }

  let scopedBookIDs: Set<string>;
  if (scope.bookID !== undefined) {
    if (!/^[A-Z0-9]{3}$/.test(scope.bookID) || !corpus.books.some(({ id }) => id === scope.bookID)) {
      throw new FixtureLoadError("SEARCH_SCOPE_INVALID");
    }
    scopedBookIDs = new Set([scope.bookID]);
  } else if (scope.testament !== undefined) {
    if (scope.testament !== "old" && scope.testament !== "new") {
      throw new FixtureLoadError("SEARCH_SCOPE_INVALID");
    }
    const expected = scope.testament === "old" ? "OT" : "NT";
    scopedBookIDs = new Set(corpus.books.filter(({ testament }) => testament === expected).map(({ id }) => id));
  } else {
    scopedBookIDs = new Set(corpus.books.map(({ id }) => id));
  }
  return scopedBookIDs;
}

function collectSearchHits(
  corpus: ScriptureCorpus,
  scopedBookIDs: Set<string>,
  parsed: ParsedSearchQuery,
  matchingReferences?: Set<string>,
): FixtureSearchHit[] {
  const hits: FixtureSearchHit[] = [];
  for (const book of corpus.books) {
    if (!scopedBookIDs.has(book.id)) continue;
    for (const chapter of book.chapters) {
      for (const verse of chapter.verses) {
        const indexedReference = `${book.id}.${chapter.number}.${verse.number}`;
        if (matchingReferences && !matchingReferences.has(indexedReference)) continue;
        const verseTokens = searchLexicalTokens(verse.text);
        const matches = searchTokensMatch(verseTokens, parsed.tokens, parsed.phrase);
        if (!matches) continue;
        hits.push({
          target: { bookID: book.id, chapter: chapter.number, verse: verse.number },
          reference: `${book.name} ${chapter.number}:${verse.number}`,
          excerpt: verse.text,
        });
      }
    }
  }
  return hits;
}

export function searchCorpusWithoutIndex(
  corpus: ScriptureCorpus,
  query: string,
  scope: FixtureSearchScope = {},
): FixtureSearchHit[] {
  const parsed = parseSearchQuery(query);
  return collectSearchHits(corpus, searchScopeBookIDs(corpus, scope), parsed);
}
