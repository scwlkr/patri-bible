import { canonMatches, canonProfile } from "./canon-profiles.ts";
import { canonicalJsonBytes, sha256Hex } from "./canonical-json.ts";
import type { EvidenceRecorder } from "./evidence.ts";
import { searchLexicalTokens } from "./search-lexicon.ts";
import {
  SCHEMA,
  type CandidateIdentities,
  type CorpusPackage,
  type ReleaseManifestPayload,
  type ScriptureCorpus,
  type SearchIndex,
} from "./types.ts";

export type VerificationCode =
  | "ACCEPTED"
  | "MANIFEST_STRUCTURE_INVALID"
  | "MANIFEST_NONDETERMINISTIC_BYTES"
  | "BAD_SIGNATURE"
  | "TRUST_KEY_MISMATCH"
  | "STATUS_NOT_APPROVED"
  | "COMPATIBILITY_MISMATCH"
  | "WARNINGS_PRESENT"
  | "PACKAGE_DIGEST_MISMATCH"
  | "NONDETERMINISTIC_BYTES"
  | "PACKAGE_STRUCTURE_INVALID"
  | "CORPUS_DIGEST_MISMATCH"
  | "INDEX_DIGEST_MISMATCH"
  | "CANON_INVALID"
  | "CORPUS_STRUCTURE_INVALID"
  | "CORPUS_REFERENCE_INVALID"
  | "INDEX_BINDING_INVALID"
  | "INDEX_REFERENCE_INVALID";

export type VerificationResult =
  | { accepted: true; code: "ACCEPTED"; identities: CandidateIdentities & { manifestDigest: string } }
  | { accepted: false; code: Exclude<VerificationCode, "ACCEPTED"> };

export interface CorpusBundleInput {
  manifestBytes: Uint8Array;
  packageBytes: Uint8Array;
  publicKeySpki: Uint8Array;
  expectedKeyID?: string;
}

export interface SignedCorpusManifestStatus {
  keyID: string;
  manifestID: string;
  manifestDigest: string;
  corpusVersion: string;
  corpusDigest: string;
  packageDigest: string;
  indexDigest: string;
  status: ReleaseManifestPayload["status"];
}

export type ManifestStatusVerificationResult =
  | { accepted: true; code: "ACCEPTED"; status: SignedCorpusManifestStatus }
  | { accepted: false; code: Exclude<VerificationCode, "ACCEPTED"> };

export interface ManifestStatusInput {
  manifestBytes: Uint8Array;
  publicKeySpki: Uint8Array;
  expectedKeyID: string;
}

interface SignedManifestEnvelope {
  schemaVersion: string;
  signedPayload: string;
  signature: {
    algorithm: string;
    format: string;
    keyId: string;
    value: string;
  };
}

const decoder = new TextDecoder("utf-8", { fatal: true });
const manifestPayloadKeys = [
  "schemaVersion", "manifestId", "sourceSnapshotDigest", "corpusVersion", "corpusDigest",
  "canonDigest", "packageDigest", "indexDigest", "compatibility", "status", "warnings",
];

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function hasExactKeys(value: Record<string, unknown>, keys: string[]): boolean {
  const actual = Object.keys(value).sort();
  const expected = [...keys].sort();
  return actual.length === expected.length && actual.every((key, index) => key === expected[index]);
}

function rejected(code: Exclude<VerificationCode, "ACCEPTED">): {
  accepted: false;
  code: Exclude<VerificationCode, "ACCEPTED">;
} {
  return { accepted: false, code };
}

function parseJson<T>(bytes: Uint8Array): T | undefined {
  try {
    return JSON.parse(decoder.decode(bytes)) as T;
  } catch {
    return undefined;
  }
}

function fromBase64(value: unknown): Uint8Array | undefined {
  if (typeof value !== "string") return undefined;
  try {
    const binary = atob(value);
    if (btoa(binary) !== value) return undefined;
    const bytes = new Uint8Array(binary.length);
    for (let index = 0; index < binary.length; index += 1) bytes[index] = binary.charCodeAt(index);
    return bytes;
  } catch {
    return undefined;
  }
}

function bytesEqual(left: Uint8Array, right: Uint8Array): boolean {
  if (left.length !== right.length) return false;
  let difference = 0;
  for (let index = 0; index < left.length; index += 1) {
    difference |= left[index]! ^ right[index]!;
  }
  return difference === 0;
}

function isDigest(value: unknown): value is string {
  return typeof value === "string" && /^[a-f0-9]{64}$/.test(value);
}

function manifestPayloadIsShaped(value: unknown): value is ReleaseManifestPayload {
  if (
    !isRecord(value)
    || !(hasExactKeys(value, manifestPayloadKeys)
      || hasExactKeys(value, [...manifestPayloadKeys, "candidateBinding"]))
  ) return false;
  const payload = value as Partial<ReleaseManifestPayload>;
  const candidateBinding = payload.candidateBinding;
  return payload.schemaVersion === SCHEMA.releaseManifest
    && typeof payload.manifestId === "string"
    && payload.manifestId.length > 0
    && typeof payload.corpusVersion === "string"
    && payload.corpusVersion.length > 0
    && isDigest(payload.sourceSnapshotDigest)
    && isDigest(payload.corpusDigest)
    && isDigest(payload.canonDigest)
    && isDigest(payload.packageDigest)
    && isDigest(payload.indexDigest)
    && Array.isArray(payload.warnings)
    && payload.warnings.every((warning) => typeof warning === "string")
    && (payload.status === "approved" || payload.status === "withdrawn" || payload.status === "quarantined")
    && Object.hasOwn(value, "compatibility")
    && (candidateBinding === undefined || (
      isRecord(candidateBinding)
      && hasExactKeys(candidateBinding, [
        "schemaVersion", "translationId", "candidateManifestDigest", "corpusManifestDigest",
        "corpusDigest", "canonDigest", "indexDigest", "packageDigest",
        "translationDetailsDigest", "status", "testOnlyProjection",
      ])
      && candidateBinding.schemaVersion === "patribible.production-candidate-binding.v1"
      && typeof candidateBinding.translationId === "string"
      && candidateBinding.translationId.length > 0
      && [
        candidateBinding.candidateManifestDigest,
        candidateBinding.corpusManifestDigest,
        candidateBinding.corpusDigest,
        candidateBinding.canonDigest,
        candidateBinding.indexDigest,
        candidateBinding.packageDigest,
        candidateBinding.translationDetailsDigest,
      ].every(isDigest)
      && candidateBinding.status === "quarantined"
      && candidateBinding.testOnlyProjection === true
    ));
}

function compatibilityIsSupported(payload: ReleaseManifestPayload): boolean {
  return isRecord(payload.compatibility)
    && hasExactKeys(payload.compatibility, ["corpusSchema", "nativeConsumer", "webConsumer"])
    && payload.compatibility.corpusSchema === SCHEMA.corpus
    && payload.compatibility.nativeConsumer === 1
    && payload.compatibility.webConsumer === 1;
}

async function verifySignature(
  signedPayload: Uint8Array,
  signature: Uint8Array,
  publicKeySpki: Uint8Array,
): Promise<boolean> {
  try {
    const publicKey = await globalThis.crypto.subtle.importKey(
      "spki",
      publicKeySpki as BufferSource,
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["verify"],
    );
    return await globalThis.crypto.subtle.verify(
      { name: "ECDSA", hash: "SHA-256" },
      publicKey,
      signature as BufferSource,
      signedPayload as BufferSource,
    );
  } catch {
    return false;
  }
}

export async function verifySignedCorpusManifestStatus(
  input: ManifestStatusInput,
): Promise<ManifestStatusVerificationResult> {
  try {
    const manifestBytes = input.manifestBytes.slice();
    const publicKeySpki = input.publicKeySpki.slice();
    const envelope = parseJson<SignedManifestEnvelope>(manifestBytes);
    if (
      !isRecord(envelope)
      || !hasExactKeys(envelope, ["schemaVersion", "signedPayload", "signature"])
      || envelope.schemaVersion !== "patribible.signed-release-manifest.v1"
      || typeof envelope.signedPayload !== "string"
      || !isRecord(envelope.signature)
      || !hasExactKeys(envelope.signature, ["algorithm", "format", "keyId", "value"])
      || envelope.signature.algorithm !== "ES256"
      || envelope.signature.format !== "ieee-p1363"
      || typeof envelope.signature.keyId !== "string"
      || envelope.signature.keyId.length === 0
    ) {
      return rejected("MANIFEST_STRUCTURE_INVALID");
    }
    if (!bytesEqual(manifestBytes, canonicalJsonBytes(envelope))) {
      return rejected("MANIFEST_NONDETERMINISTIC_BYTES");
    }
    if (envelope.signature.keyId !== input.expectedKeyID) return rejected("TRUST_KEY_MISMATCH");
    const signedPayload = fromBase64(envelope.signedPayload);
    const signature = fromBase64(envelope.signature.value);
    if (!signedPayload || !signature || signature.length !== 64) {
      return rejected("MANIFEST_STRUCTURE_INVALID");
    }
    if (!(await verifySignature(signedPayload, signature, publicKeySpki))) {
      return rejected("BAD_SIGNATURE");
    }
    const payload = parseJson<ReleaseManifestPayload>(signedPayload);
    if (!manifestPayloadIsShaped(payload)) return rejected("MANIFEST_STRUCTURE_INVALID");
    if (!bytesEqual(signedPayload, canonicalJsonBytes(payload))) {
      return rejected("MANIFEST_NONDETERMINISTIC_BYTES");
    }
    if (!compatibilityIsSupported(payload)) return rejected("COMPATIBILITY_MISMATCH");
    if (payload.warnings.length > 0) return rejected("WARNINGS_PRESENT");
    return {
      accepted: true,
      code: "ACCEPTED",
      status: {
        keyID: envelope.signature.keyId,
        manifestID: payload.manifestId,
        manifestDigest: await sha256Hex(manifestBytes),
        corpusVersion: payload.corpusVersion,
        corpusDigest: payload.corpusDigest,
        packageDigest: payload.packageDigest,
        indexDigest: payload.indexDigest,
        status: payload.status,
      },
    };
  } catch {
    return rejected("MANIFEST_STRUCTURE_INVALID");
  }
}

function validateCorpus(corpus: ScriptureCorpus): VerificationCode | undefined {
  if (
    !isRecord(corpus)
    || !(
      hasExactKeys(corpus, ["schemaVersion", "corpusVersion", "sourceSnapshotDigest", "translation", "canon", "warnings", "books"])
      || hasExactKeys(corpus, ["schemaVersion", "corpusVersion", "sourceSnapshotDigest", "translation", "canon", "warnings", "allowedVerseGaps", "books"])
    )
    || corpus.schemaVersion !== SCHEMA.corpus
    || typeof corpus.corpusVersion !== "string"
    || !isDigest(corpus.sourceSnapshotDigest)
    || !isRecord(corpus.translation)
    || !hasExactKeys(corpus.translation, [
      "id", "name", "edition", "rightsNotice", "requiredNotice", "officialSource", "sourceDate",
    ])
    || ![
      corpus.translation.id,
      corpus.translation.name,
      corpus.translation.edition,
      corpus.translation.rightsNotice,
      corpus.translation.requiredNotice,
      corpus.translation.officialSource,
      corpus.translation.sourceDate,
    ].every((value) => typeof value === "string" && value.length > 0)
    || !isRecord(corpus.canon)
    || !hasExactKeys(corpus.canon, ["id", "bookIds"])
    || !canonProfile(corpus.canon.id)
    || !Array.isArray(corpus.canon.bookIds)
    || !Array.isArray(corpus.warnings)
    || !corpus.warnings.every((warning) => typeof warning === "string")
    || !Array.isArray(corpus.books)
  ) {
    return "CORPUS_STRUCTURE_INVALID";
  }
  if (corpus.warnings.length > 0) return "WARNINGS_PRESENT";
  const allowedVerseGaps = corpus.allowedVerseGaps ?? [];
  if (!Array.isArray(allowedVerseGaps) || allowedVerseGaps.some((gap) => (
    !isRecord(gap)
    || !hasExactKeys(gap, ["bookId", "chapter", "afterVerse", "beforeVerse"])
    || typeof gap.bookId !== "string"
    || !Number.isInteger(gap.chapter) || (gap.chapter as number) < 1
    || !Number.isInteger(gap.afterVerse) || (gap.afterVerse as number) < 1
    || !Number.isInteger(gap.beforeVerse)
    || (gap.beforeVerse as number) <= (gap.afterVerse as number) + 1
  ))) return "CORPUS_STRUCTURE_INVALID";
  const unusedVerseGaps = new Set(allowedVerseGaps.map((gap) => (
    `${gap.bookId}.${gap.chapter}:${gap.afterVerse}:${gap.beforeVerse}`
  )));
  if (unusedVerseGaps.size !== allowedVerseGaps.length) return "CORPUS_STRUCTURE_INVALID";
  if (
    !canonMatches(corpus.canon.id, corpus.canon.bookIds)
    || !canonMatches(corpus.canon.id, corpus.books.map((book) => book?.id))
  ) {
    return "CANON_INVALID";
  }

  const references = new Set<string>();
  for (const [bookIndex, book] of corpus.books.entries()) {
    if (
      !isRecord(book)
      || !hasExactKeys(book, ["id", "name", "order", "testament", "chapters"])
      || typeof book.id !== "string"
      || typeof book.name !== "string"
      || book.name.length === 0
      || !Number.isInteger(book.order)
      || book.order !== bookIndex + 1
      || book.testament !== (bookIndex < canonProfile(corpus.canon.id)!.oldTestamentCount ? "OT" : "NT")
      || !Array.isArray(book.chapters)
      || book.chapters.length === 0
    ) {
      return "CORPUS_STRUCTURE_INVALID";
    }
    for (const [chapterIndex, chapter] of book.chapters.entries()) {
      if (
        !isRecord(chapter)
        || !hasExactKeys(chapter, ["number", "verses"])
        || !Number.isInteger(chapter.number)
        || chapter.number !== chapterIndex + 1
        || !Array.isArray(chapter.verses)
        || chapter.verses.length === 0
      ) {
        return "CORPUS_STRUCTURE_INVALID";
      }
      let priorVerseNumber = 0;
      for (const [verseIndex, verse] of chapter.verses.entries()) {
        const presentation = isRecord(verse) ? verse.presentation : undefined;
        const validPresentation = presentation === undefined || (
          isRecord(presentation)
          && hasExactKeys(presentation, ["blocks", "headings", "footnotes"])
          && Array.isArray(presentation.blocks)
          && presentation.blocks.every((block) => (
            isRecord(block)
            && hasExactKeys(block, ["style", "level", "paragraphStart", "text"])
            && (block.style === "prose" || block.style === "poetry" || block.style === "list")
            && (block.style === "prose"
              ? block.level === null
              : Number.isInteger(block.level)
                && (block.level as number) >= 1
                && (block.level as number) <= 3)
            && typeof block.paragraphStart === "boolean"
            && typeof block.text === "string"
            && block.text.length > 0
          ))
          && Array.isArray(presentation.headings)
          && presentation.headings.every((heading) => (
            isRecord(heading)
            && hasExactKeys(heading, ["level", "kind", "text"])
            && Number.isInteger(heading.level)
            && (heading.level as number) >= 1
            && (heading.level as number) <= 3
            && (heading.kind === "heading" || heading.kind === "reference")
            && typeof heading.text === "string"
            && heading.text.length > 0
          ))
          && Array.isArray(presentation.footnotes)
          && presentation.footnotes.every((footnote) => (
            isRecord(footnote)
            && hasExactKeys(footnote, ["caller", "reference", "text"])
            && [footnote.caller, footnote.reference, footnote.text]
              .every((value) => typeof value === "string" && value.length > 0)
          ))
        );
        if (
          !isRecord(verse)
          || !(
            hasExactKeys(verse, ["number", "text"])
            || hasExactKeys(verse, ["number", "text", "presentation"])
          )
          || !Number.isInteger(verse.number)
          || (verseIndex === 0
            ? verse.number !== 1
            : verse.number !== priorVerseNumber + 1
              && !unusedVerseGaps.delete(
                `${book.id}.${chapter.number}:${priorVerseNumber}:${String(verse.number)}`,
              ))
          || typeof verse.text !== "string"
          || !validPresentation
          || (isRecord(presentation)
            && Array.isArray(presentation.blocks)
            && presentation.blocks.map((block) => (block as { text: string }).text).join(" ") !== verse.text)
          || (verse.text.length === 0 && (
            !isRecord(presentation)
            || !Array.isArray(presentation.footnotes)
            || presentation.footnotes.length === 0
          ))
        ) {
          return "CORPUS_STRUCTURE_INVALID";
        }
        priorVerseNumber = verse.number as number;
        const reference = `${book.id}.${chapter.number}.${verse.number}`;
        if (references.has(reference)) return "CORPUS_REFERENCE_INVALID";
        references.add(reference);
      }
    }
  }
  if (unusedVerseGaps.size > 0) return "CORPUS_STRUCTURE_INVALID";
  return undefined;
}

function validateIndex(index: SearchIndex, corpus: ScriptureCorpus, corpusDigest: string): VerificationCode | undefined {
  if (
    !isRecord(index)
    || !hasExactKeys(index, ["schemaVersion", "corpusVersion", "corpusDigest", "postings"])
    || index.schemaVersion !== SCHEMA.searchIndex
    || index.corpusVersion !== corpus.corpusVersion
  ) {
    return "INDEX_BINDING_INVALID";
  }
  if (index.corpusDigest !== corpusDigest) return "INDEX_BINDING_INVALID";
  if (!index.postings || typeof index.postings !== "object" || Array.isArray(index.postings)) {
    return "INDEX_REFERENCE_INVALID";
  }

  const references = new Set<string>();
  const expectedPostings = new Map<string, Set<string>>();
  for (const book of corpus.books) {
    for (const chapter of book.chapters) {
      for (const verse of chapter.verses) {
        const reference = `${book.id}.${chapter.number}.${verse.number}`;
        references.add(reference);
        for (const token of searchLexicalTokens(verse.text)) {
          const postingReferences = expectedPostings.get(token) ?? new Set<string>();
          postingReferences.add(reference);
          expectedPostings.set(token, postingReferences);
        }
      }
    }
  }
  if (Object.keys(index.postings).length !== expectedPostings.size) return "INDEX_REFERENCE_INVALID";
  for (const [token, postingReferences] of Object.entries(index.postings)) {
    const normalizedToken = searchLexicalTokens(token);
    if (
      normalizedToken.length !== 1
      || normalizedToken[0] !== token
      || !Array.isArray(postingReferences)
      || postingReferences.length === 0
    ) {
      return "INDEX_REFERENCE_INVALID";
    }
    if (postingReferences.some((reference) => typeof reference !== "string" || !references.has(reference))) {
      return "INDEX_REFERENCE_INVALID";
    }
    const expectedReferences = [...(expectedPostings.get(token) ?? [])].sort();
    if (
      postingReferences.length !== expectedReferences.length
      || postingReferences.some((reference, position) => reference !== expectedReferences[position])
    ) {
      return "INDEX_REFERENCE_INVALID";
    }
  }
  return undefined;
}

async function verifyCorpusBundleUnchecked(input: CorpusBundleInput): Promise<VerificationResult> {
  const envelope = parseJson<SignedManifestEnvelope>(input.manifestBytes);
  if (
    !isRecord(envelope)
    || !hasExactKeys(envelope, ["schemaVersion", "signedPayload", "signature"])
    || envelope.schemaVersion !== "patribible.signed-release-manifest.v1"
    || typeof envelope.signedPayload !== "string"
    || !isRecord(envelope.signature)
    || !hasExactKeys(envelope.signature, ["algorithm", "format", "keyId", "value"])
    || envelope.signature.algorithm !== "ES256"
    || envelope.signature.format !== "ieee-p1363"
    || typeof envelope.signature.keyId !== "string"
    || envelope.signature.keyId.length === 0
  ) {
    return rejected("MANIFEST_STRUCTURE_INVALID");
  }
  if (!bytesEqual(input.manifestBytes, canonicalJsonBytes(envelope))) {
    return rejected("MANIFEST_NONDETERMINISTIC_BYTES");
  }
  const signedPayload = fromBase64(envelope.signedPayload);
  const signature = fromBase64(envelope.signature.value);
  if (!signedPayload || !signature || signature.length !== 64) return rejected("MANIFEST_STRUCTURE_INVALID");
  if (input.expectedKeyID !== undefined && envelope.signature.keyId !== input.expectedKeyID) {
    return rejected("TRUST_KEY_MISMATCH");
  }
  if (!(await verifySignature(signedPayload, signature, input.publicKeySpki))) return rejected("BAD_SIGNATURE");

  const payload = parseJson<ReleaseManifestPayload>(signedPayload);
  if (!manifestPayloadIsShaped(payload)) return rejected("MANIFEST_STRUCTURE_INVALID");
  if (!bytesEqual(signedPayload, canonicalJsonBytes(payload))) return rejected("MANIFEST_NONDETERMINISTIC_BYTES");
  if (payload.status !== "approved") return rejected("STATUS_NOT_APPROVED");
  if (!compatibilityIsSupported(payload)) {
    return rejected("COMPATIBILITY_MISMATCH");
  }
  if (payload.warnings.length > 0) return rejected("WARNINGS_PRESENT");
  if ((await sha256Hex(input.packageBytes)) !== payload.packageDigest) return rejected("PACKAGE_DIGEST_MISMATCH");

  const corpusPackage = parseJson<CorpusPackage>(input.packageBytes);
  if (
    !isRecord(corpusPackage)
    || !hasExactKeys(corpusPackage, ["schemaVersion", "corpusVersion", "corpusBytes", "indexBytes"])
    || corpusPackage.schemaVersion !== SCHEMA.package
    || corpusPackage.corpusVersion !== payload.corpusVersion
    || typeof corpusPackage.corpusBytes !== "string"
    || typeof corpusPackage.indexBytes !== "string"
  ) {
    return rejected("PACKAGE_STRUCTURE_INVALID");
  }
  if (!bytesEqual(input.packageBytes, canonicalJsonBytes(corpusPackage))) return rejected("NONDETERMINISTIC_BYTES");
  const corpusBytes = fromBase64(corpusPackage.corpusBytes);
  const indexBytes = fromBase64(corpusPackage.indexBytes);
  if (!corpusBytes || !indexBytes) return rejected("PACKAGE_STRUCTURE_INVALID");
  if ((await sha256Hex(corpusBytes)) !== payload.corpusDigest) return rejected("CORPUS_DIGEST_MISMATCH");
  if ((await sha256Hex(indexBytes)) !== payload.indexDigest) return rejected("INDEX_DIGEST_MISMATCH");

  const corpus = parseJson<ScriptureCorpus>(corpusBytes);
  const index = parseJson<SearchIndex>(indexBytes);
  if (!corpus || !index || !bytesEqual(corpusBytes, canonicalJsonBytes(corpus)) || !bytesEqual(indexBytes, canonicalJsonBytes(index))) {
    return rejected("NONDETERMINISTIC_BYTES");
  }
  if (corpus.corpusVersion !== payload.corpusVersion || corpus.sourceSnapshotDigest !== payload.sourceSnapshotDigest) {
    return rejected("CORPUS_REFERENCE_INVALID");
  }
  const corpusFailure = validateCorpus(corpus);
  if (corpusFailure && corpusFailure !== "ACCEPTED") return rejected(corpusFailure);
  if ((await sha256Hex(canonicalJsonBytes(corpus.canon))) !== payload.canonDigest) return rejected("CANON_INVALID");
  const indexFailure = validateIndex(index, corpus, payload.corpusDigest);
  if (indexFailure && indexFailure !== "ACCEPTED") return rejected(indexFailure);

  return {
    accepted: true,
    code: "ACCEPTED",
    identities: {
      sourceSnapshotDigest: payload.sourceSnapshotDigest,
      corpusDigest: payload.corpusDigest,
      canonDigest: payload.canonDigest,
      indexDigest: payload.indexDigest,
      packageDigest: payload.packageDigest,
      manifestPayloadDigest: await sha256Hex(signedPayload),
      manifestDigest: await sha256Hex(input.manifestBytes),
    },
  };
}

export async function verifyCorpusBundle(input: CorpusBundleInput): Promise<VerificationResult> {
  try {
    return await verifyCorpusBundleUnchecked(snapshotCorpusBundleInput(input));
  } catch {
    return rejected("MANIFEST_STRUCTURE_INVALID");
  }
}

export async function verifyAndRecordCorpusBundle(
  input: CorpusBundleInput,
  consumer: string,
  recorder: EvidenceRecorder,
): Promise<VerificationResult> {
  const snapshot = snapshotCorpusBundleInput(input);
  const result = await verifyCorpusBundle(snapshot);
  await recorder.append({
    consumer,
    manifestDigest: await sha256Hex(snapshot.manifestBytes),
    outcome: result.accepted ? "accepted" : "rejected",
    code: result.code,
  });
  return result;
}

function snapshotCorpusBundleInput(input: CorpusBundleInput): CorpusBundleInput {
  return {
    manifestBytes: input.manifestBytes.slice(),
    packageBytes: input.packageBytes.slice(),
    publicKeySpki: input.publicKeySpki.slice(),
    ...(input.expectedKeyID === undefined ? {} : { expectedKeyID: input.expectedKeyID }),
  };
}
