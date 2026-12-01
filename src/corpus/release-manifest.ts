import { canonicalJsonBytes, sha256Hex } from "./canonical-json.ts";

export const CORPUS_RELEASE_TRANSLATION_IDS = [
  "kjv-1769",
  "webp-2020",
  "bsb-third-printing",
] as const;

export type CorpusReleaseTranslationID = typeof CORPUS_RELEASE_TRANSLATION_IDS[number];

export interface CorpusReleaseManifestTranslation {
  translationId: CorpusReleaseTranslationID;
  candidateManifestDigest: string;
  corpusEvidenceRecordDigest: string;
  clearancePacketDigest: string;
  corpusVersion: string;
  corpusDigest: string;
  indexDigest: string;
  packageDigest: string;
  translationDetailsDigest: string;
}

export async function corpusArtifactReleaseDigest(
  translation: CorpusReleaseManifestTranslation,
): Promise<string> {
  return sha256Hex(canonicalJsonBytes(translation));
}

export interface CorpusReleaseManifestPayload {
  schemaVersion: "patribible.corpus-release-manifest.v1";
  releaseId: string;
  canonId: "protestant-66";
  canonDigest: string;
  compatibility: {
    corpusSchema: "patribible.production-corpus.v1";
    nativeConsumer: 1;
    webConsumer: 1;
  };
  evidence: {
    candidateBuildEvidenceDigest: string;
    clearanceEvidenceDigest: string;
    crossReaderEvidenceDigest: string;
  };
  translations: CorpusReleaseManifestTranslation[];
  status: "approved";
  warnings: string[];
}

export type CorpusReleaseVerificationCode =
  | "ACCEPTED"
  | "MANIFEST_STRUCTURE_INVALID"
  | "MANIFEST_NONDETERMINISTIC_BYTES"
  | "BAD_SIGNATURE"
  | "TRUST_KEY_MISMATCH"
  | "STATUS_NOT_APPROVED"
  | "COMPATIBILITY_MISMATCH"
  | "WARNINGS_PRESENT"
  | "TRANSLATION_SET_MISMATCH"
  | "APPROVAL_REQUIRED"
  | "APPROVAL_STRUCTURE_INVALID"
  | "APPROVAL_BINDING_MISMATCH";

export interface CorpusReleaseManifestInput {
  manifestBytes: Uint8Array;
  approvalBytes?: Uint8Array;
  publicKeySpki: Uint8Array;
  expectedKeyID: string;
}

export type CorpusReleaseVerificationResult =
  | {
    accepted: true;
    code: "ACCEPTED";
    release: {
      keyID: string;
      releaseId: string;
      manifestDigest: string;
      payloadDigest: string;
      translations: CorpusReleaseManifestTranslation[];
    };
  }
  | { accepted: false; code: Exclude<CorpusReleaseVerificationCode, "ACCEPTED"> };

interface SignedCorpusReleaseManifestEnvelope {
  schemaVersion: string;
  signedPayload: string;
  signature: {
    algorithm: string;
    format: string;
    keyId: string;
    value: string;
  };
}

interface CorpusReleaseApprovalPayload {
  schemaVersion: "patribible.corpus-release-approval.v1";
  releaseId: string;
  releaseManifestDigest: string;
  releaseManifestPayloadDigest: string;
  reviewAttestationDigest: string;
  approvalAuthorizationAttestationDigest: string;
  approvalConfirmationDigest: string;
  keyCustodyAttestationDigest: string;
  preparedEvidenceDigest: string;
  reviewPacketDigest: string;
  signedEvidenceTipDigest: string;
  status: "approved";
}

const decoder = new TextDecoder("utf-8", { fatal: true });
const payloadKeys = [
  "schemaVersion",
  "releaseId",
  "canonId",
  "canonDigest",
  "compatibility",
  "evidence",
  "translations",
  "status",
  "warnings",
];
const translationKeys = [
  "translationId",
  "candidateManifestDigest",
  "corpusEvidenceRecordDigest",
  "clearancePacketDigest",
  "corpusVersion",
  "corpusDigest",
  "indexDigest",
  "packageDigest",
  "translationDetailsDigest",
];

function rejected(
  code: Exclude<CorpusReleaseVerificationCode, "ACCEPTED">,
): CorpusReleaseVerificationResult {
  return { accepted: false, code };
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function hasExactKeys(value: Record<string, unknown>, keys: readonly string[]): boolean {
  const actual = Object.keys(value).sort();
  const expected = [...keys].sort();
  return actual.length === expected.length
    && actual.every((key, index) => key === expected[index]);
}

function isDigest(value: unknown): value is string {
  return typeof value === "string" && /^[a-f0-9]{64}$/.test(value);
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
    const decoded = new Uint8Array(binary.length);
    for (let index = 0; index < binary.length; index += 1) {
      decoded[index] = binary.charCodeAt(index);
    }
    return decoded;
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

export function corpusReleaseManifestPayloadIsShaped(
  value: unknown,
): value is CorpusReleaseManifestPayload {
  if (!isRecord(value) || !hasExactKeys(value, payloadKeys)) return false;
  const payload = value as Partial<CorpusReleaseManifestPayload>;
  return payload.schemaVersion === "patribible.corpus-release-manifest.v1"
    && typeof payload.releaseId === "string"
    && payload.releaseId.length > 0
    && payload.canonId === "protestant-66"
    && isDigest(payload.canonDigest)
    && isRecord(payload.compatibility)
    && hasExactKeys(payload.compatibility, ["corpusSchema", "nativeConsumer", "webConsumer"])
    && isRecord(payload.evidence)
    && hasExactKeys(payload.evidence, [
      "candidateBuildEvidenceDigest",
      "clearanceEvidenceDigest",
      "crossReaderEvidenceDigest",
    ])
    && [
      payload.evidence.candidateBuildEvidenceDigest,
      payload.evidence.clearanceEvidenceDigest,
      payload.evidence.crossReaderEvidenceDigest,
    ].every(isDigest)
    && Array.isArray(payload.translations)
    && payload.translations.every((translation) => (
      isRecord(translation)
      && hasExactKeys(translation, translationKeys)
      && typeof translation.translationId === "string"
      && typeof translation.corpusVersion === "string"
      && translation.corpusVersion.length > 0
      && [
        translation.candidateManifestDigest,
        translation.corpusEvidenceRecordDigest,
        translation.clearancePacketDigest,
        translation.corpusDigest,
        translation.indexDigest,
        translation.packageDigest,
        translation.translationDetailsDigest,
      ].every(isDigest)
    ))
    && (payload.status === "approved" || typeof payload.status === "string")
    && Array.isArray(payload.warnings)
    && payload.warnings.every((warning) => typeof warning === "string");
}

async function verifySignature(
  payload: Uint8Array,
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
      payload as BufferSource,
    );
  } catch {
    return false;
  }
}

export async function verifyCorpusReleaseManifestSignature(
  input: CorpusReleaseManifestInput,
): Promise<CorpusReleaseVerificationResult> {
  try {
    const manifestBytes = input.manifestBytes.slice();
    const publicKeySpki = input.publicKeySpki.slice();
    const envelope = parseJson<SignedCorpusReleaseManifestEnvelope>(manifestBytes);
    if (
      !isRecord(envelope)
      || !hasExactKeys(envelope, ["schemaVersion", "signedPayload", "signature"])
      || envelope.schemaVersion !== "patribible.signed-corpus-release-manifest.v1"
      || typeof envelope.signedPayload !== "string"
      || !isRecord(envelope.signature)
      || !hasExactKeys(envelope.signature, ["algorithm", "format", "keyId", "value"])
      || envelope.signature.algorithm !== "ES256"
      || envelope.signature.format !== "ieee-p1363"
      || typeof envelope.signature.keyId !== "string"
      || envelope.signature.keyId.length === 0
    ) return rejected("MANIFEST_STRUCTURE_INVALID");
    if (!bytesEqual(manifestBytes, canonicalJsonBytes(envelope))) {
      return rejected("MANIFEST_NONDETERMINISTIC_BYTES");
    }
    if (envelope.signature.keyId !== input.expectedKeyID) return rejected("TRUST_KEY_MISMATCH");
    const payloadBytes = fromBase64(envelope.signedPayload);
    const signatureBytes = fromBase64(envelope.signature.value);
    if (!payloadBytes || !signatureBytes || signatureBytes.length !== 64) {
      return rejected("MANIFEST_STRUCTURE_INVALID");
    }
    if (!(await verifySignature(payloadBytes, signatureBytes, publicKeySpki))) {
      return rejected("BAD_SIGNATURE");
    }
    const payload = parseJson<CorpusReleaseManifestPayload>(payloadBytes);
    if (!corpusReleaseManifestPayloadIsShaped(payload)) {
      return rejected("MANIFEST_STRUCTURE_INVALID");
    }
    if (!bytesEqual(payloadBytes, canonicalJsonBytes(payload))) {
      return rejected("MANIFEST_NONDETERMINISTIC_BYTES");
    }
    if (payload.status !== "approved") return rejected("STATUS_NOT_APPROVED");
    if (
      payload.compatibility.corpusSchema !== "patribible.production-corpus.v1"
      || payload.compatibility.nativeConsumer !== 1
      || payload.compatibility.webConsumer !== 1
    ) return rejected("COMPATIBILITY_MISMATCH");
    if (payload.warnings.length > 0) return rejected("WARNINGS_PRESENT");
    if (
      payload.translations.length !== CORPUS_RELEASE_TRANSLATION_IDS.length
      || payload.translations.some((translation, index) => (
        translation.translationId !== CORPUS_RELEASE_TRANSLATION_IDS[index]
      ))
    ) return rejected("TRANSLATION_SET_MISMATCH");

    return {
      accepted: true,
      code: "ACCEPTED",
      release: {
        keyID: envelope.signature.keyId,
        releaseId: payload.releaseId,
        manifestDigest: await sha256Hex(manifestBytes),
        payloadDigest: await sha256Hex(payloadBytes),
        translations: payload.translations.map((translation) => ({ ...translation })),
      },
    };
  } catch {
    return rejected("MANIFEST_STRUCTURE_INVALID");
  }
}

export async function verifySignedCorpusReleaseManifest(
  input: CorpusReleaseManifestInput,
): Promise<CorpusReleaseVerificationResult> {
  const manifest = await verifyCorpusReleaseManifestSignature(input);
  if (!manifest.accepted) return manifest;
  if (!input.approvalBytes) return rejected("APPROVAL_REQUIRED");
  try {
    const approvalBytes = input.approvalBytes.slice();
    const envelope = parseJson<SignedCorpusReleaseManifestEnvelope>(approvalBytes);
    if (
      !isRecord(envelope)
      || !hasExactKeys(envelope, ["schemaVersion", "signedPayload", "signature"])
      || envelope.schemaVersion !== "patribible.signed-corpus-release-approval.v1"
      || typeof envelope.signedPayload !== "string"
      || !isRecord(envelope.signature)
      || !hasExactKeys(envelope.signature, ["algorithm", "format", "keyId", "value"])
      || envelope.signature.algorithm !== "ES256"
      || envelope.signature.format !== "ieee-p1363"
      || envelope.signature.keyId !== input.expectedKeyID
    ) return rejected("APPROVAL_STRUCTURE_INVALID");
    if (!bytesEqual(approvalBytes, canonicalJsonBytes(envelope))) {
      return rejected("APPROVAL_STRUCTURE_INVALID");
    }
    const payloadBytes = fromBase64(envelope.signedPayload);
    const signatureBytes = fromBase64(envelope.signature.value);
    if (!payloadBytes || !signatureBytes || signatureBytes.length !== 64) {
      return rejected("APPROVAL_STRUCTURE_INVALID");
    }
    if (!(await verifySignature(payloadBytes, signatureBytes, input.publicKeySpki))) {
      return rejected("BAD_SIGNATURE");
    }
    const approval = parseJson<CorpusReleaseApprovalPayload>(payloadBytes);
    if (
      !isRecord(approval)
      || !hasExactKeys(approval, [
        "schemaVersion",
        "releaseId",
        "releaseManifestDigest",
        "releaseManifestPayloadDigest",
        "reviewAttestationDigest",
        "approvalAuthorizationAttestationDigest",
        "approvalConfirmationDigest",
        "keyCustodyAttestationDigest",
        "preparedEvidenceDigest",
        "reviewPacketDigest",
        "signedEvidenceTipDigest",
        "status",
      ])
      || approval.schemaVersion !== "patribible.corpus-release-approval.v1"
      || approval.status !== "approved"
      || ![
        approval.releaseManifestDigest,
        approval.releaseManifestPayloadDigest,
        approval.reviewAttestationDigest,
        approval.approvalAuthorizationAttestationDigest,
        approval.approvalConfirmationDigest,
        approval.keyCustodyAttestationDigest,
        approval.preparedEvidenceDigest,
        approval.reviewPacketDigest,
        approval.signedEvidenceTipDigest,
      ].every(isDigest)
      || !bytesEqual(payloadBytes, canonicalJsonBytes(approval))
    ) return rejected("APPROVAL_STRUCTURE_INVALID");
    if (
      approval.releaseId !== manifest.release.releaseId
      || approval.releaseManifestDigest !== manifest.release.manifestDigest
      || approval.releaseManifestPayloadDigest !== manifest.release.payloadDigest
    ) return rejected("APPROVAL_BINDING_MISMATCH");
    return manifest;
  } catch {
    return rejected("APPROVAL_STRUCTURE_INVALID");
  }
}
