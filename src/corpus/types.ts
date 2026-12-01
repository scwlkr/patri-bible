import type { CanonID } from "./canon-profiles.ts";

export const SCHEMA = {
  sourceSnapshot: "patribible.source-snapshot.fixture.v1",
  corpus: "patribible.corpus.v1",
  searchIndex: "patribible.search-index.v1",
  package: "patribible.corpus-package.v1",
  releaseManifest: "patribible.release-manifest.v1",
  evidence: "patribible.corpus-evidence.v1",
} as const;

export interface FixtureVerse {
  number: number;
  text: string;
  presentation?: FixtureVersePresentation;
}

export interface FixtureVersePresentation {
  blocks: Array<{
    style: "prose" | "poetry" | "list";
    level: number | null;
    paragraphStart: boolean;
    text: string;
  }>;
  headings: Array<{ level: number; kind: "heading" | "reference"; text: string }>;
  footnotes: Array<{ caller: string; reference: string; text: string }>;
}

export interface FixtureVerseGap {
  bookId: string;
  chapter: number;
  afterVerse: number;
  beforeVerse: number;
}

export interface FixtureChapter {
  number: number;
  verses: FixtureVerse[];
}

export interface FixtureBook {
  id: string;
  name: string;
  order: number;
  testament: "OT" | "NT";
  chapters: FixtureChapter[];
}

export interface SourceSnapshot {
  schemaVersion: typeof SCHEMA.sourceSnapshot;
  fixture: true;
  snapshotId: string;
  canonId?: CanonID;
  origin: string;
  retrievedAt: string;
  translation: {
    id: string;
    name: string;
    edition: string;
    rightsNotice: string;
    requiredNotice: string;
    officialSource: string;
    sourceDate: string;
  };
  warnings: string[];
  allowedVerseGaps?: FixtureVerseGap[];
  books: FixtureBook[];
}

interface ProductionCandidateBindingIdentity {
  schemaVersion: "patribible.production-candidate-binding.v1";
  translationId: string;
  candidateManifestDigest: string;
  corpusManifestDigest: string;
  corpusDigest: string;
  canonDigest: string;
  indexDigest: string;
  packageDigest: string;
  translationDetailsDigest: string;
}

export type ProductionCandidateBinding = ProductionCandidateBindingIdentity & (
  | { status: "quarantined"; testOnlyProjection: true }
  | { status: "approved"; testOnlyProjection: false }
);

export interface ScriptureCorpus {
  schemaVersion: typeof SCHEMA.corpus;
  corpusVersion: string;
  sourceSnapshotDigest: string;
  translation: SourceSnapshot["translation"];
  canon: {
    id: CanonID;
    bookIds: string[];
  };
  warnings: string[];
  allowedVerseGaps?: FixtureVerseGap[];
  books: FixtureBook[];
}

export interface SearchIndex {
  schemaVersion: typeof SCHEMA.searchIndex;
  corpusVersion: string;
  corpusDigest: string;
  postings: Record<string, string[]>;
}

export interface CorpusPackage {
  schemaVersion: typeof SCHEMA.package;
  corpusVersion: string;
  corpusBytes: string;
  indexBytes: string;
}

export interface ReleaseManifestPayload {
  schemaVersion: typeof SCHEMA.releaseManifest;
  manifestId: string;
  sourceSnapshotDigest: string;
  corpusVersion: string;
  corpusDigest: string;
  canonDigest: string;
  packageDigest: string;
  indexDigest: string;
  compatibility: {
    corpusSchema: typeof SCHEMA.corpus;
    nativeConsumer: 1;
    webConsumer: 1;
  };
  status: "approved" | "withdrawn" | "quarantined";
  warnings: string[];
  candidateBinding?: ProductionCandidateBinding;
}

export interface CandidateIdentities {
  sourceSnapshotDigest: string;
  corpusDigest: string;
  canonDigest: string;
  indexDigest: string;
  packageDigest: string;
  manifestPayloadDigest: string;
}

export interface CandidateBuild {
  sourceSnapshot: SourceSnapshot;
  corpus: ScriptureCorpus;
  searchIndex: SearchIndex;
  corpusPackage: CorpusPackage;
  manifestPayload: ReleaseManifestPayload;
  sourceSnapshotBytes: Uint8Array;
  corpusBytes: Uint8Array;
  indexBytes: Uint8Array;
  packageBytes: Uint8Array;
  manifestPayloadBytes: Uint8Array;
  identities: CandidateIdentities;
}
