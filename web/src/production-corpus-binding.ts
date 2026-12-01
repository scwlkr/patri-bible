import { canonicalJsonBytes } from "../../src/corpus/canonical-json.ts";
import type { ProductionCandidateBinding } from "../../src/corpus/types.ts";
import { FixtureLoadError } from "./fixture-reader.ts";
import { verifyProductionCorpusReleaseForWebReader } from "./production-corpus-release.ts";

export interface ApprovedCorpusBinding {
  schemaVersion: "patribible.approved-native-corpus-binding.v1";
  releaseId: string;
  releaseManifestDigest: string;
  releasePayloadDigest: string;
  translationId: string;
  candidateManifestDigest: string;
  corpusEvidenceRecordDigest: string;
  clearancePacketDigest: string;
  candidateCorpusManifestDigest: string;
  candidateCorpusDigest: string;
  candidateIndexDigest: string;
  candidatePackageDigest: string;
  translationDetailsDigest: string;
  sourceSnapshotDigest: string;
  corpusVersion: string;
  projectionCorpusDigest: string;
  projectionCanonDigest: string;
  projectionIndexDigest: string;
  projectionPackageDigest: string;
  status: "approved";
  testOnlyProjection: false;
}

const decoder = new TextDecoder("utf-8", { fatal: true });
const digestPattern = /^[a-f0-9]{64}$/u;
const approvedBindingKeys = [
  "schemaVersion", "releaseId", "releaseManifestDigest", "releasePayloadDigest",
  "translationId", "candidateManifestDigest", "corpusEvidenceRecordDigest",
  "clearancePacketDigest", "candidateCorpusManifestDigest", "candidateCorpusDigest",
  "candidateIndexDigest", "candidatePackageDigest", "translationDetailsDigest",
  "sourceSnapshotDigest", "corpusVersion", "projectionCorpusDigest",
  "projectionCanonDigest", "projectionIndexDigest", "projectionPackageDigest", "status",
  "testOnlyProjection",
] as const;

export function exactKeys(value: unknown, keys: readonly string[]): value is Record<string, unknown> {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  const actual = Object.keys(value).sort();
  const expected = [...keys].sort();
  return actual.length === expected.length
    && actual.every((key, index) => key === expected[index]);
}

function bytesEqual(left: Uint8Array, right: Uint8Array): boolean {
  return left.length === right.length && left.every((byte, index) => byte === right[index]);
}

export function canonicalObject<T>(bytes: Uint8Array): T {
  const value = JSON.parse(decoder.decode(bytes)) as T;
  if (!bytesEqual(bytes, canonicalJsonBytes(value))) {
    throw new FixtureLoadError("CORPUS_STRUCTURE_INVALID");
  }
  return value;
}

export function base64Bytes(value: string): Uint8Array {
  try {
    const binary = atob(value);
    return Uint8Array.from(binary, (character) => character.charCodeAt(0));
  } catch {
    throw new FixtureLoadError("CORPUS_STRUCTURE_INVALID");
  }
}

export function approvedCandidateBinding(binding: ApprovedCorpusBinding): ProductionCandidateBinding {
  return {
    schemaVersion: "patribible.production-candidate-binding.v1",
    translationId: binding.translationId,
    candidateManifestDigest: binding.candidateManifestDigest,
    corpusManifestDigest: binding.candidateCorpusManifestDigest,
    corpusDigest: binding.candidateCorpusDigest,
    canonDigest: binding.projectionCanonDigest,
    indexDigest: binding.candidateIndexDigest,
    packageDigest: binding.candidatePackageDigest,
    translationDetailsDigest: binding.translationDetailsDigest,
    status: "approved",
    testOnlyProjection: false,
  };
}

export type AcceptedCorpusRelease = Extract<
  Awaited<ReturnType<typeof verifyProductionCorpusReleaseForWebReader>>,
  { accepted: true }
>;

export async function verifyApprovedBinding(
  bindingBytes: Uint8Array,
  releaseManifestBytes: Uint8Array,
  releaseApprovalBytes: Uint8Array,
): Promise<{ binding: ApprovedCorpusBinding; release: AcceptedCorpusRelease }> {
  const release = await verifyProductionCorpusReleaseForWebReader(
    releaseManifestBytes,
    releaseApprovalBytes,
  );
  if (!release.accepted) throw new FixtureLoadError(release.code);
  try {
    const binding = canonicalObject<ApprovedCorpusBinding>(bindingBytes);
    if (
      !exactKeys(binding, approvedBindingKeys)
      || binding.schemaVersion !== "patribible.approved-native-corpus-binding.v1"
      || binding.status !== "approved"
      || binding.testOnlyProjection !== false
      || ![
        binding.releaseManifestDigest, binding.releasePayloadDigest,
        binding.candidateManifestDigest, binding.corpusEvidenceRecordDigest,
        binding.clearancePacketDigest, binding.candidateCorpusManifestDigest,
        binding.candidateCorpusDigest, binding.candidateIndexDigest,
        binding.candidatePackageDigest, binding.translationDetailsDigest,
        binding.sourceSnapshotDigest, binding.projectionCorpusDigest,
        binding.projectionCanonDigest, binding.projectionIndexDigest,
        binding.projectionPackageDigest,
      ].every((value) => typeof value === "string" && digestPattern.test(value))
    ) throw new Error("binding");
    const approved = release.release.translations.find(
      ({ translationId }) => translationId === binding.translationId,
    );
    if (
      !approved
      || binding.releaseId !== release.release.releaseId
      || binding.releaseManifestDigest !== release.release.manifestDigest
      || binding.releasePayloadDigest !== release.release.payloadDigest
      || binding.candidateManifestDigest !== approved.candidateManifestDigest
      || binding.corpusEvidenceRecordDigest !== approved.corpusEvidenceRecordDigest
      || binding.clearancePacketDigest !== approved.clearancePacketDigest
      || binding.candidateCorpusDigest !== approved.corpusDigest
      || binding.candidateIndexDigest !== approved.indexDigest
      || binding.candidatePackageDigest !== approved.packageDigest
      || binding.translationDetailsDigest !== approved.translationDetailsDigest
      || binding.corpusVersion !== approved.corpusVersion
    ) throw new Error("release");
    return { binding, release };
  } catch (error) {
    if (error instanceof FixtureLoadError) throw error;
    throw new FixtureLoadError("APPROVED_CORPUS_BINDING_INVALID");
  }
}
