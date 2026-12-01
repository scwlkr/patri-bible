import { defaultLocalProfile, isLocalProfileData, isPortableLocalProfile, isProfilePresentation, isProfileReference, isProfileTarget, profileReferenceKey, type LocalProfileData, type PortableLocalProfile } from "./local-profile.ts";
import type { StoredReaderState } from "./reader-state.ts";

// Read-only boundary for already-stored v1 data. No current model or writer
// retains the retired bookmarks. Validate the complete source before projection.
const record = (v: unknown): v is Record<string, unknown> => v !== null && typeof v === "object" && !Array.isArray(v);
const exact = (v: Record<string, unknown>, fields: string[]) => Object.keys(v).length === fields.length && fields.every((k) => Object.hasOwn(v, k));
export function retiredKindMatchesTarget(kind: unknown, target: { chapter: number; verse?: number; endVerse?: number }): boolean {
  switch (kind) {
    case "book": return target.chapter === 1 && target.verse === undefined && target.endVerse === undefined;
    case "chapter": return target.verse === undefined && target.endVerse === undefined;
    case "verse": return target.verse !== undefined && target.endVerse === undefined;
    case "range": return target.verse !== undefined && target.endVerse !== undefined;
    default: return false;
  }
}
export function readRetiredProfileDataV1(value: unknown): LocalProfileData {
  if (!record(value) || !exact(value, ["highlights", "folders", "saves", "readingPlaces", "legacyBookmarks"])
    || !Array.isArray(value.legacyBookmarks) || value.legacyBookmarks.length > 10_000) throw new Error("Invalid retired profile");
  const ids = new Set<string>();
  for (const bookmark of value.legacyBookmarks) {
    if (!record(bookmark) || !exact(bookmark, ["kind", "reference"]) || !isProfileReference(bookmark.reference)
      || !retiredKindMatchesTarget(bookmark.kind, bookmark.reference.target)) throw new Error("Invalid retired bookmark");
    const id = `${bookmark.kind}:${profileReferenceKey(bookmark.reference)}`;
    if (ids.has(id)) throw new Error("Duplicate retired bookmark");
    ids.add(id);
  }
  const { legacyBookmarks: _retired, ...profile } = value;
  if (!isLocalProfileData(profile)) throw new Error("Invalid active profile records");
  return profile;
}
export function readRetiredProfileV1(value: unknown): PortableLocalProfile {
  if (!record(value) || !exact(value, ["format", "schemaVersion", "reader", "profile"])
    || value.format !== "patribible-profile" || value.schemaVersion !== 1
    || new TextEncoder().encode(JSON.stringify(value)).length > 2 * 1024 * 1024) throw new Error("Invalid retired profile document");
  const result = { ...value, schemaVersion: 2, profile: readRetiredProfileDataV1(value.profile) };
  if (!isPortableLocalProfile(result)) throw new Error("Invalid retired profile document");
  return result;
}
export function readRetiredReaderV1(value: unknown): StoredReaderState {
  if (!record(value) || ![4, 5].includes(Object.keys(value).length)
    || !["schemaVersion", "resume", "bookmarks", "presentation"].every((k) => Object.hasOwn(value, k))
    || Object.keys(value).some((k) => !["schemaVersion", "resume", "bookmarks", "presentation", "profile"].includes(k))
    || value.schemaVersion !== 1 || !isProfilePresentation(value.presentation)
    || value.resume !== null && !isProfileReference(value.resume)
    || !Array.isArray(value.bookmarks) || value.bookmarks.length > 10_000) throw new Error("Invalid retired Reader");
  const ids = new Set<string>();
  for (const bookmark of value.bookmarks) {
    if (!record(bookmark) || !exact(bookmark, ["kind", "target"]) || !isProfileTarget(bookmark.target)
      || !retiredKindMatchesTarget(bookmark.kind, bookmark.target)) throw new Error("Invalid retired bookmark");
    const id = JSON.stringify([bookmark.kind, bookmark.target.bookID, bookmark.target.chapter, bookmark.target.verse ?? null, bookmark.target.endVerse ?? null]);
    if (ids.has(id)) throw new Error("Duplicate retired bookmark");
    ids.add(id);
  }
  return { schemaVersion: 2, resume: value.resume as StoredReaderState["resume"], presentation: value.presentation,
    profile: Object.hasOwn(value, "profile") ? readRetiredProfileDataV1(value.profile) : defaultLocalProfile() };
}
