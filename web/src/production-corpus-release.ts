import { verifySignedCorpusReleaseManifest } from "../../src/corpus/release-manifest.ts";

export const PRODUCTION_CORPUS_RELEASE_KEY_ID = "patribible-corpus-release-p256-v1";
export const PRODUCTION_CORPUS_RELEASE_PUBLIC_KEY_PEM = `-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEQpGhl5Rq4XF+NoEYEQhCH50T6zAX
Ffl1BrqgIM7zBftkkzRR7ycsE9AnVKqO41535qL2jV4akZ4izCvJPkUtoQ==
-----END PUBLIC KEY-----
`;

function publicKeyBytes(pem: string): Uint8Array {
  const encoded = pem
    .replace("-----BEGIN PUBLIC KEY-----", "")
    .replace("-----END PUBLIC KEY-----", "")
    .replace(/\s/g, "");
  const binary = atob(encoded);
  return Uint8Array.from(binary, (character) => character.charCodeAt(0));
}

export async function verifyProductionCorpusReleaseForWebReader(
  manifestBytes: Uint8Array,
  approvalBytes: Uint8Array,
) {
  return verifySignedCorpusReleaseManifest({
    manifestBytes,
    approvalBytes,
    publicKeySpki: publicKeyBytes(PRODUCTION_CORPUS_RELEASE_PUBLIC_KEY_PEM),
    expectedKeyID: PRODUCTION_CORPUS_RELEASE_KEY_ID,
  });
}
