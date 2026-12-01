import { createHash } from "node:crypto";
import { mkdir, readFile, rename, rm, writeFile } from "node:fs/promises";
import { dirname } from "node:path";
import { fileURLToPath } from "node:url";

const base = "https://patribible.com/web-corpus/v1/";
const root = new URL("../", import.meta.url);
const web = "web/public/web-corpus/v1/";
const ios = "ios/PatriBible/Scripture/";

const assets = [
  ["manifest.json", "efc145bc19fe95de5adc8433982c7b570eb096c93561eea7d32c368405795860", [web + "manifest.json", ios + "release-manifest.json"]],
  ["approval.json", "b512dbfebdced31bccc0f3b3b2835d733d9faad5644a5ea463a4db9c20b9380f", [web + "approval.json", ios + "release-approval.json"]],
  ["kjv-1769/manifest.json", "e7c93c4edde24ddde5730daca56e07d7d630a4618efc4c5dce16bfd9b332f6e3", [web + "kjv-1769/manifest.json"]],
  ["kjv-1769/package.json", "9def65b3b6d9d3a9b86be2bfbaf2ddcd75b87e5c2c627f85eac679b7570a05a0", [ios + "kjv-1769-package.json"]],
];

const destination = (path) => fileURLToPath(new URL(path, root));
const sha256 = (bytes) => createHash("sha256").update(bytes).digest("hex");

async function writeAtomically(path, bytes) {
  const target = destination(path);
  const pending = target + "." + process.pid + ".tmp";
  await mkdir(dirname(target), { recursive: true });
  try {
    await writeFile(pending, bytes);
    await rename(pending, target);
  } finally {
    await rm(pending, { force: true });
  }
}

async function prepare([part, digest, paths]) {
  const cached = await readFile(destination(paths[0])).catch((error) => {
    if (error.code !== "ENOENT") throw error;
    return null;
  });
  let bytes = cached;
  if (!bytes || sha256(bytes) !== digest) {
    const response = await fetch(new URL(part, base), {
      redirect: "error",
      signal: AbortSignal.timeout(60_000),
    });
    if (!response.ok) throw new Error(`Scripture download failed for ${part} (${response.status})`);
    bytes = Buffer.from(await response.arrayBuffer());
    if (sha256(bytes) !== digest) throw new Error(`Scripture digest mismatch for ${part}`);
  }
  await Promise.all(paths.map((path) => writeAtomically(path, bytes)));
}

await Promise.all(assets.map(prepare));
const startup = JSON.parse(await readFile(destination(web + "kjv-1769/manifest.json"), "utf8"));
// The public startup document is canonical JSON. Its nested binding uses
// the same key order and encoding as the standalone native binding.
await writeAtomically(ios + "kjv-1769-binding.json", JSON.stringify(startup.approvedBinding));

for (const [source, name] of [
  ...["patri-bible-mark.svg", "patri-bible-favicon-light.svg", "patri-bible-favicon-dark.svg", "patri-bible-favicon-mask.svg", "part-of-wlkr-si-light.svg", "part-of-wlkr-si-dark.svg"].map((name) =>
    ["assets/" + name, "brand/" + name]),
  ...["SourceSerif4-Variable.ttf", "SourceSans3-Variable.ttf", "Source-Serif-4-OFL.txt", "Source-Sans-3-OFL.txt"].map((name) =>
    ["fonts/" + name, "brand/fonts/" + name]),
  ["exports/app-icon-light-180.png", "brand/apple-touch-icon.png"],
  ["exports/app-icon-light-180.png", "apple-touch-icon.png"],
  ["exports/favicon-light.ico", "brand/favicon-light.ico"],
  ["exports/favicon-light.ico", "favicon.ico"],
  ["exports/favicon-dark.ico", "brand/favicon-dark.ico"],
]) {
  await writeAtomically("web/public/" + name, await readFile(destination("brand/production/" + source)));
}
console.log("Prepared pinned King James Version reading files for web and iPhone.");
