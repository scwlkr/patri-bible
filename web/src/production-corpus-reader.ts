import { canonMatches } from "../../src/corpus/canon-profiles.ts";
import { canonicalJsonBytes, sha256Hex } from "../../src/corpus/canonical-json.ts";
import type { CorpusPackage, ScriptureCorpus, SearchIndex } from "../../src/corpus/types.ts";
import { FixtureLoadError, openPassage, searchCorpus, searchCorpusWithoutIndex, type FixtureManifestIdentity, type SignedFixtureReader } from "./fixture-reader.ts";
import { approvedCandidateBinding, base64Bytes, canonicalObject, exactKeys, verifyApprovedBinding, type AcceptedCorpusRelease, type ApprovedCorpusBinding } from "./production-corpus-binding.ts";

const decoder = new TextDecoder("utf-8", { fatal: true });
const startupKeys = ["schemaVersion", "approvedBinding", "corpus"] as const;

interface ProductionWebStartup {
  schemaVersion: "patribible.production-web-startup.v2";
  approvedBinding: ApprovedCorpusBinding;
  corpus: ScriptureCorpus;
}

export interface ApprovedProductionCorpusInput {
  bindingBytes: Uint8Array;
  packageBytes: Uint8Array;
  releaseManifestBytes: Uint8Array;
  releaseApprovalBytes: Uint8Array;
}

async function verifyProjectionCorpus(
  binding: ApprovedCorpusBinding,
  corpusBytes: Uint8Array,
): Promise<ScriptureCorpus> {
  if (await sha256Hex(corpusBytes) !== binding.projectionCorpusDigest) {
    throw new Error("projection");
  }
  const corpus = canonicalObject<ScriptureCorpus>(corpusBytes);
  if (
    corpus.schemaVersion !== "patribible.corpus.v1"
    || corpus.corpusVersion !== binding.corpusVersion
    || corpus.sourceSnapshotDigest !== binding.sourceSnapshotDigest
    || corpus.translation.id !== binding.translationId
    || !canonMatches(corpus.canon.id, corpus.canon.bookIds)
    || corpus.books.map(({ id }) => id).join("\0") !== corpus.canon.bookIds.join("\0")
    || await sha256Hex(canonicalJsonBytes(corpus.canon)) !== binding.projectionCanonDigest
  ) throw new Error("corpus");
  return corpus;
}

async function approvedReader(
  binding: ApprovedCorpusBinding,
  release: AcceptedCorpusRelease,
  bindingBytes: Uint8Array,
  corpus: ScriptureCorpus,
  index?: SearchIndex,
): Promise<SignedFixtureReader> {
  const manifest: FixtureManifestIdentity = {
    schemaVersion: "patribible.release-manifest.v1",
    id: `${release.release.releaseId}-${binding.translationId}`,
    digest: await sha256Hex(bindingBytes),
    sourceSnapshotDigest: binding.sourceSnapshotDigest,
    corpusVersion: binding.corpusVersion,
    corpusDigest: binding.projectionCorpusDigest,
    canonDigest: binding.projectionCanonDigest,
    packageDigest: binding.projectionPackageDigest,
    indexDigest: binding.projectionIndexDigest,
    compatibility: {
      corpusSchema: "patribible.corpus.v1",
      nativeConsumer: 1,
      webConsumer: 1,
    },
    status: "approved",
    candidateBinding: approvedCandidateBinding(binding),
  };
  return {
    open(target = { bookID: "GEN", chapter: 1, verse: 1 }) {
      return openPassage(corpus, manifest, target, "Verified approved corpus");
    },
    search(query, scope) {
      return index
        ? searchCorpus(corpus, index, query, scope)
        : searchCorpusWithoutIndex(corpus, query, scope);
    },
  };
}

export async function verifyApprovedProductionCorpus(
  input: ApprovedProductionCorpusInput,
): Promise<SignedFixtureReader> {
  const { binding, release } = await verifyApprovedBinding(
    input.bindingBytes,
    input.releaseManifestBytes,
    input.releaseApprovalBytes,
  );
  if (await sha256Hex(input.packageBytes) !== binding.projectionPackageDigest) {
    throw new FixtureLoadError("PACKAGE_DIGEST_MISMATCH");
  }
  try {
    const packageDocument = canonicalObject<CorpusPackage>(input.packageBytes);
    if (
      !exactKeys(packageDocument, ["schemaVersion", "corpusVersion", "corpusBytes", "indexBytes"])
      || packageDocument.schemaVersion !== "patribible.corpus-package.v1"
      || packageDocument.corpusVersion !== binding.corpusVersion
      || typeof packageDocument.corpusBytes !== "string"
      || typeof packageDocument.indexBytes !== "string"
    ) throw new Error("package");
    const corpusBytes = base64Bytes(packageDocument.corpusBytes);
    const indexBytes = base64Bytes(packageDocument.indexBytes);
    if (await sha256Hex(indexBytes) !== binding.projectionIndexDigest) throw new Error("projection");
    const corpus = await verifyProjectionCorpus(binding, corpusBytes);
    const index = canonicalObject<SearchIndex>(indexBytes);
    if (
      index.schemaVersion !== "patribible.search-index.v1"
      || index.corpusVersion !== binding.corpusVersion
      || index.corpusDigest !== binding.projectionCorpusDigest
    ) throw new Error("corpus");
    return approvedReader(binding, release, input.bindingBytes, corpus, index);
  } catch (error) {
    if (error instanceof FixtureLoadError) throw error;
    throw new FixtureLoadError("APPROVED_CORPUS_BINDING_INVALID");
  }
}

export async function verifyApprovedProductionStartup(
  startupBytes: Uint8Array,
  releaseManifestBytes: Uint8Array,
  releaseApprovalBytes: Uint8Array,
): Promise<SignedFixtureReader> {
  try {
    const startup = JSON.parse(decoder.decode(startupBytes)) as ProductionWebStartup;
    if (
      !exactKeys(startup, startupKeys)
      || startup.schemaVersion !== "patribible.production-web-startup.v2"
      || !startup.approvedBinding
      || !startup.corpus
    ) throw new Error("startup");
    const bindingBytes = canonicalJsonBytes(startup.approvedBinding);
    const corpusBytes = canonicalJsonBytes(startup.corpus);
    const { binding, release } = await verifyApprovedBinding(
      bindingBytes,
      releaseManifestBytes,
      releaseApprovalBytes,
    );
    const corpus = await verifyProjectionCorpus(binding, corpusBytes);
    return approvedReader(binding, release, bindingBytes, corpus);
  } catch (error) {
    if (
      error instanceof FixtureLoadError
      && !["CORPUS_STRUCTURE_INVALID"].includes(error.code)
    ) throw error;
    throw new FixtureLoadError("APPROVED_CORPUS_BINDING_INVALID");
  }
}
