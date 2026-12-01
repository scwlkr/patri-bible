import { readRetiredReaderV1 } from "./retired-profile-v1.ts";
import type { ReaderPresentation, StoredReaderState } from "./reader-state.ts";
import type { FixturePassageTarget } from "./fixture-reader.ts";
import { defaultLocalProfile, exportLocalProfile, isLocalProfileData, isProfileReference, serializeLocalProfile } from "./local-profile.ts";

export class ReaderStateStorageError extends Error {
  readonly code: "READER_STATE_CORRUPT" | "READER_STATE_UNAVAILABLE";

  constructor(code: "READER_STATE_CORRUPT" | "READER_STATE_UNAVAILABLE") {
    super(code);
    this.name = "ReaderStateStorageError";
    this.code = code;
  }
}

const readerStateMaximumBytes = 4 * 1024 * 1024;

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function hasExactKeys(
  value: Record<string, unknown>,
  required: readonly string[],
  optional: readonly string[] = [],
): boolean {
  const keys = Object.keys(value);
  const allowed = new Set([...required, ...optional]);
  return required.every((key) => Object.hasOwn(value, key))
    && keys.every((key) => allowed.has(key));
}

function isPresentation(value: unknown): value is ReaderPresentation {
  if (!isRecord(value) || !hasExactKeys(value, [
    "textSize",
    "typeTreatment",
    "lineSpacing",
    "readingMeasure",
    "appearance",
  ])) {
    return false;
  }
  return ["small", "standard", "large"].includes(String(value.textSize))
    && ["serif", "system"].includes(String(value.typeTreatment))
    && ["compact", "standard", "relaxed"].includes(String(value.lineSpacing))
    && ["focused", "standard", "wide"].includes(String(value.readingMeasure))
    && ["light", "paper", "dark"].includes(String(value.appearance));
}

export function isStoredReaderState(value: unknown): value is StoredReaderState {
  if (!isRecord(value) || !hasExactKeys(value, [
    "schemaVersion",
    "resume",
    "presentation",
  ], ["profile"])) {
    return false;
  }
  if (value.schemaVersion !== 2 || !isPresentation(value.presentation)) {
    return false;
  }
  if (value.resume !== null) {
    if (!isProfileReference(value.resume)) {
      return false;
    }
  }
  if (Object.hasOwn(value, "profile") && !isLocalProfileData(value.profile)) return false;
  return true;
}

export function decodeStoredReaderState(value: unknown): StoredReaderState | null {
  if (value === null || value === undefined) return null;
  if (typeof value !== "string" || new TextEncoder().encode(value).length > readerStateMaximumBytes) throw new ReaderStateStorageError("READER_STATE_CORRUPT");
  try {
    let state: unknown = JSON.parse(value);
    if (isRecord(state) && state.schemaVersion === 1) state = readRetiredReaderV1(state);
    if (!isStoredReaderState(state)) throw new Error();
    return { ...state, profile: state.profile ?? defaultLocalProfile() };
  } catch { throw new ReaderStateStorageError("READER_STATE_CORRUPT"); }
}
export function encodeStoredReaderState(state: StoredReaderState, defaultTranslationID: string): string {
  const value = JSON.stringify(state);
  if (!isStoredReaderState(state) || new TextEncoder().encode(value).length > readerStateMaximumBytes) throw new ReaderStateStorageError("READER_STATE_CORRUPT");
  serializeLocalProfile(exportLocalProfile(state, defaultTranslationID));
  return value;
}
