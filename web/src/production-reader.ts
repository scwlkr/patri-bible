import { corpusArtifactReleaseDigest } from "../../src/corpus/release-manifest.ts";
import { createApprovedTranslationLibrary } from "./approved-translation-library.ts";
import { FixtureLoadError } from "./fixture-reader.ts";
import { verifyApprovedProductionStartup } from "./production-corpus-reader.ts";
import { verifyProductionCorpusReleaseForWebReader } from "./production-corpus-release.ts";

const corpusRoot = "/web-corpus/v1";
const edition = { id: "kjv-1769", name: "King James Version" } as const;

async function fetchBytes(path: string): Promise<Uint8Array> {
  const response = await fetch(`${corpusRoot}/${path}`, { credentials: "omit" });
  if (!response.ok) throw new FixtureLoadError("DELIVERY_FAILED");
  return new Uint8Array(await response.arrayBuffer());
}

export async function loadApprovedProductionTranslationLibrary() {
  const [manifest, approval, startup] = await Promise.all([
    fetchBytes("manifest.json"),
    fetchBytes("approval.json"),
    fetchBytes(`${edition.id}/manifest.json`),
  ]);
  const release = await verifyProductionCorpusReleaseForWebReader(manifest, approval);
  if (!release.accepted) throw new FixtureLoadError(release.code);
  const member = release.release.translations.find(({ translationId }) => translationId === edition.id);
  if (!member) throw new FixtureLoadError("TRANSLATION_UNAVAILABLE");
  const reader = await verifyApprovedProductionStartup(startup, manifest, approval);
  const releases = new Map([[edition.id, await corpusArtifactReleaseDigest(member)]]);
  return createApprovedTranslationLibrary([edition], releases, async () => reader);
}
