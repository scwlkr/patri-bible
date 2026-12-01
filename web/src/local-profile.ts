import { readRetiredProfileV1 } from "./retired-profile-v1.ts";
import type { ReaderPresentation, StoredReaderState } from "./reader-state.ts";
import type { FixturePassageTarget } from "./fixture-reader.ts";

export interface ProfileReference { translationID: string; target: FixturePassageTarget }
export interface ProfileHighlight { reference: ProfileReference; color: "yellow" | "green" | "blue" | "pink" | "purple" }
export interface ProfileFolder { id: string; name: string }
export interface ProfileSave { reference: ProfileReference; folderIDs: string[] }
export interface ProfileReadingPlace { slot: number; reference: ProfileReference }
export interface LocalProfileData {
  highlights: ProfileHighlight[];
  folders: ProfileFolder[];
  saves: ProfileSave[];
  readingPlaces: ProfileReadingPlace[];
}
export interface PortableLocalProfile {
  format: "patribible-profile";
  schemaVersion: 2;
  reader: { resume: ProfileReference | null; presentation: ReaderPresentation };
  profile: LocalProfileData;
}
export const LOCAL_PROFILE_MAXIMUM_BYTES = 2 * 1024 * 1024;
export const DEFAULT_PROFILE_FOLDER = Object.freeze({ id: "saved", name: "Saved verses" });
export function defaultLocalProfile(): LocalProfileData {
  return { highlights: [], folders: [{ ...DEFAULT_PROFILE_FOLDER }], saves: [], readingPlaces: [] };
}
export class LocalProfileError extends Error {
  constructor(message: string) { super(message); this.name = "LocalProfileError"; }
}
function record(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}
function keys(value: Record<string, unknown>, required: string[], optional: string[] = []): boolean {
  return required.every((key) => Object.hasOwn(value, key))
    && Object.keys(value).every((key) => required.includes(key) || optional.includes(key));
}
const positive = (value: unknown): value is number => Number.isSafeInteger(value) && Number(value) > 0;
export function isProfileTarget(value: unknown): value is FixturePassageTarget {
  return record(value) && keys(value, ["bookID", "chapter"], ["verse", "endVerse"])
    && typeof value.bookID === "string" && /^[A-Z0-9]{3}$/.test(value.bookID) && positive(value.chapter)
    && (!Object.hasOwn(value, "verse") || positive(value.verse))
    && (!Object.hasOwn(value, "endVerse") || (positive(value.verse) && positive(value.endVerse) && value.endVerse >= value.verse));
}
export function isProfileReference(value: unknown): value is ProfileReference {
  return record(value) && keys(value, ["translationID", "target"])
    && typeof value.translationID === "string" && /^[a-z0-9][a-z0-9-]{0,79}$/.test(value.translationID)
    && isProfileTarget(value.target);
}
export function isProfilePresentation(value: unknown): value is ReaderPresentation {
  return record(value) && keys(value, ["textSize", "typeTreatment", "lineSpacing", "readingMeasure", "appearance"])
    && typeof value.textSize === "string" && ["small", "standard", "large"].includes(value.textSize)
    && typeof value.typeTreatment === "string" && ["serif", "system"].includes(value.typeTreatment)
    && typeof value.lineSpacing === "string" && ["compact", "standard", "relaxed"].includes(value.lineSpacing)
    && typeof value.readingMeasure === "string" && ["focused", "standard", "wide"].includes(value.readingMeasure)
    && typeof value.appearance === "string" && ["light", "paper", "dark"].includes(value.appearance);
}
export function profileReferenceKey(reference: ProfileReference): string {
  const { target } = reference;
  return [reference.translationID, target.bookID, target.chapter, target.verse ?? "", target.endVerse ?? ""].join(":");
}
const unique = <T>(values: T[], key: (value: T) => string | number): boolean => new Set(values.map(key)).size === values.length;
const boundedArray = (value: unknown, maximum = 10_000): value is unknown[] => Array.isArray(value) && value.length <= maximum;
export function isLocalProfileData(value: unknown): value is LocalProfileData {
  if (!record(value) || !keys(value, ["highlights", "folders", "saves", "readingPlaces"])) return false;
  if (!boundedArray(value.highlights) || !boundedArray(value.folders, 1_000) || !boundedArray(value.saves)
    || !boundedArray(value.readingPlaces, 3)) return false;
  if (!value.folders.every((folder): folder is ProfileFolder => record(folder) && keys(folder, ["id", "name"])
    && typeof folder.id === "string" && /^[a-zA-Z0-9][a-zA-Z0-9_-]{0,79}$/.test(folder.id)
    && typeof folder.name === "string" && folder.name === folder.name.trim() && folder.name.length > 0
    && Array.from(folder.name).length <= 80 && !/[\uD800-\uDFFF]/u.test(folder.name))) return false;
  if (!unique(value.folders, (folder) => folder.id) || !unique(value.folders, (folder) => folder.name.toLowerCase())) return false;
  const defaultFolder = value.folders.find((folder) => folder.id === DEFAULT_PROFILE_FOLDER.id);
  if (!defaultFolder || defaultFolder.name !== DEFAULT_PROFILE_FOLDER.name) return false;
  const folderIDs = new Set(value.folders.map((folder) => folder.id));
  if (!value.highlights.every((highlight): highlight is ProfileHighlight => record(highlight) && keys(highlight, ["reference", "color"])
    && isProfileReference(highlight.reference) && highlight.reference.target.verse !== undefined
    && highlight.reference.target.endVerse === undefined && typeof highlight.color === "string"
    && ["yellow", "green", "blue", "pink", "purple"].includes(highlight.color))) return false;
  if (!unique(value.highlights, (highlight) => profileReferenceKey(highlight.reference))) return false;
  if (!value.saves.every((save): save is ProfileSave => record(save) && keys(save, ["reference", "folderIDs"])
    && isProfileReference(save.reference) && save.reference.target.verse !== undefined
    && boundedArray(save.folderIDs, 1_000) && save.folderIDs.length > 0
    && save.folderIDs.every((id) => typeof id === "string" && folderIDs.has(id)) && new Set(save.folderIDs).size === save.folderIDs.length)) return false;
  if (!unique(value.saves, (save) => profileReferenceKey(save.reference))) return false;
  if (!value.readingPlaces.every((place): place is ProfileReadingPlace => record(place) && keys(place, ["slot", "reference"])
    && positive(place.slot) && place.slot <= 3 && isProfileReference(place.reference))) return false;
  if (!unique(value.readingPlaces, (place) => place.slot)) return false;
  return true;
}
export function isPortableLocalProfile(value: unknown): value is PortableLocalProfile {
  return record(value) && keys(value, ["format", "schemaVersion", "reader", "profile"])
    && value.format === "patribible-profile" && value.schemaVersion === 2
    && record(value.reader) && keys(value.reader, ["resume", "presentation"])
    && (value.reader.resume === null || isProfileReference(value.reader.resume))
    && isProfilePresentation(value.reader.presentation) && isLocalProfileData(value.profile);
}
export function parseLocalProfile(text: string): PortableLocalProfile {
  if (new TextEncoder().encode(text).length > LOCAL_PROFILE_MAXIMUM_BYTES) throw new LocalProfileError("This profile exceeds the 2 MiB file limit.");
  let value: unknown;
  try { value = JSON.parse(text); } catch { throw new LocalProfileError("This file is not valid JSON. Your local profile has not changed."); }
  if (record(value) && value.schemaVersion === 1) {
    try { value = readRetiredProfileV1(value); } catch { throw new LocalProfileError("This profile has invalid or incomplete records. Your local profile has not changed."); }
  }
  if (record(value) && value.format === "patribible-profile" && value.schemaVersion !== 2) {
    throw new LocalProfileError("This profile version is not supported. Your local profile has not changed.");
  }
  if (!isPortableLocalProfile(value)) throw new LocalProfileError("This profile has invalid or incomplete records. Your local profile has not changed.");
  return value;
}
export function decodeLocalProfileFile(bytes: ArrayBuffer | Uint8Array): PortableLocalProfile {
  if (bytes.byteLength > LOCAL_PROFILE_MAXIMUM_BYTES) throw new LocalProfileError("This profile exceeds the 2 MiB file limit.");
  let text: string;
  try { text = new TextDecoder("utf-8", { fatal: true }).decode(bytes); }
  catch { throw new LocalProfileError("This file is not valid UTF-8. Your local profile has not changed."); }
  return parseLocalProfile(text);
}
export function exportLocalProfile(state: StoredReaderState, defaultTranslationID: string): PortableLocalProfile {
  const profile = state.profile ?? defaultLocalProfile();
  const result: PortableLocalProfile = {
    format: "patribible-profile", schemaVersion: 2,
    reader: { resume: state.resume, presentation: state.presentation },
    profile,
  };
  // Validate the whole result; overflow is an error, never a truncated export.
  if (!isPortableLocalProfile(result)) throw new LocalProfileError("The complete profile exceeds supported record limits. Nothing was exported or removed.");
  return result;
}
export function serializeLocalProfile(profile: PortableLocalProfile): string {
  const text = JSON.stringify(profile);
  parseLocalProfile(text);
  return text;
}
export function mergeLocalProfiles(current: PortableLocalProfile, incoming: PortableLocalProfile): PortableLocalProfile {
  if (!isPortableLocalProfile(current) || !isPortableLocalProfile(incoming)) throw new LocalProfileError("Invalid profile. Your local profile has not changed.");
  const folders = current.profile.folders.map((folder) => ({ ...folder }));
  const remap = new Map<string, string>();
  for (const folder of incoming.profile.folders) {
    const existing = folders.find(({ id }) => id === folder.id)
      ?? folders.find(({ name }) => name.toLowerCase() === folder.name.toLowerCase());
    remap.set(folder.id, existing?.id ?? folder.id);
    if (!existing) folders.push({ ...folder });
  }
  const highlights = new Map(current.profile.highlights.map((highlight) => [profileReferenceKey(highlight.reference), highlight]));
  for (const highlight of incoming.profile.highlights) if (!highlights.has(profileReferenceKey(highlight.reference))) highlights.set(profileReferenceKey(highlight.reference), highlight);
  const saves = new Map(current.profile.saves.map((save) => [profileReferenceKey(save.reference), { ...save, folderIDs: [...save.folderIDs] }]));
  for (const save of incoming.profile.saves) {
    const id = profileReferenceKey(save.reference);
    const existing = saves.get(id);
    saves.set(id, { reference: save.reference, folderIDs: [...new Set([...(existing?.folderIDs ?? []), ...save.folderIDs.map((folderID) => remap.get(folderID)!)])] });
  }
  const readingPlaces = current.profile.readingPlaces.map((place) => ({ ...place }));
  for (const place of incoming.profile.readingPlaces) {
    const existing = readingPlaces.find(({ slot }) => slot === place.slot);
    if (!existing) readingPlaces.push(place);
    else if (profileReferenceKey(existing.reference) !== profileReferenceKey(place.reference)) {
      throw new LocalProfileError("A reading place uses the same slot with a different reference. Nothing changed. Keep your current backup, then choose Replace to use the imported profile.");
    }
  }
  const result: PortableLocalProfile = { ...current, profile: { folders, highlights: [...highlights.values()], saves: [...saves.values()], readingPlaces } };
  if (!isPortableLocalProfile(result)) throw new LocalProfileError("Merging would exceed supported record limits. Your local profile has not changed.");
  return result;
}
export function stateByImportingProfile(state: StoredReaderState, incoming: PortableLocalProfile, mode: "merge" | "replace", defaultTranslationID: string): StoredReaderState {
  if (!isPortableLocalProfile(incoming)) throw new LocalProfileError("Invalid profile. Your local profile has not changed.");
  const profile = mode === "merge" ? mergeLocalProfiles(exportLocalProfile(state, defaultTranslationID), incoming) : incoming;
  // Preflight the final portable bytes, including merged records, before any
  // caller can persist or acknowledge an import that cannot be exported later.
  serializeLocalProfile(profile);
  return { ...state, resume: profile.reader.resume, presentation: profile.reader.presentation,
    profile: profile.profile };
}
export function unavailableProfileEditions(profile: PortableLocalProfile, available: readonly string[]): string[] {
  const references = [...profile.profile.highlights, ...profile.profile.saves, ...profile.profile.readingPlaces].map(({ reference }) => reference);
  if (profile.reader.resume) references.push(profile.reader.resume);
  const known = new Set(available);
  return [...new Set(references.map(({ translationID }) => translationID).filter((id) => !known.has(id)))].sort();
}
