import {
  FixtureLoadError,
  type FixturePassage,
  type FixturePassageTarget,
  type FixtureTranslationID,
  type SignedFixtureTranslationLibrary,
} from "./fixture-reader.ts";
import { decodeStoredReaderState, encodeStoredReaderState, ReaderStateStorageError } from "./reader-state-codec.ts";
export { ReaderStateStorageError } from "./reader-state-codec.ts";
import { IndexedDBReaderStateBackend, ReaderStorageConflict, type AcknowledgedReaderMutation, type ReaderMutationGuard, type ReaderStamp } from "./reader-storage.ts";
import { LocalProfileError } from "./local-profile.ts";
import { defaultLocalProfile, type LocalProfileData, type ProfileReference } from "./local-profile.ts";

export type ReaderTextSize = "small" | "standard" | "large";
export type ReaderTypeTreatment = "serif" | "system";
export type ReaderLineSpacing = "compact" | "standard" | "relaxed";
export type ReaderMeasure = "focused" | "standard" | "wide";
export type ReaderAppearance = "light" | "paper" | "dark";

export interface ReaderPresentation {
  textSize: ReaderTextSize;
  typeTreatment: ReaderTypeTreatment;
  lineSpacing: ReaderLineSpacing;
  readingMeasure: ReaderMeasure;
  appearance: ReaderAppearance;
}

export type ReaderPresentationChange = {
  [Field in keyof ReaderPresentation]: { field: Field; value: ReaderPresentation[Field] }
}[keyof ReaderPresentation];

/** A Display control changes only its selected field in the latest durable state. */
export function stateByChangingReaderPresentation(state: StoredReaderState, change: ReaderPresentationChange): StoredReaderState {
  return { ...state, presentation: { ...state.presentation, [change.field]: change.value } };
}

export interface StoredReaderState {
  schemaVersion: 2;
  resume: ProfileReference | null;
  presentation: ReaderPresentation;
  profile?: LocalProfileData;
}

export const DEFAULT_READER_PRESENTATION: Readonly<ReaderPresentation> = Object.freeze({
  textSize: "standard",
  typeTreatment: "serif",
  lineSpacing: "standard",
  readingMeasure: "standard",
  appearance: "paper",
});

export function defaultReaderState(): StoredReaderState {
  return {
    schemaVersion: 2,
    resume: null,
    presentation: { ...DEFAULT_READER_PRESENTATION },
    profile: defaultLocalProfile(),
  };
}

export type ReaderStateLoadResult =
  | { kind: "missing" }
  | { kind: "ready"; state: StoredReaderState }
  | { kind: "rejected"; code: "READER_STATE_CORRUPT" | "READER_STATE_UNAVAILABLE" };

export interface ReaderStateBackend {
  read(): Promise<unknown>;
  write(value: string, signal?: AbortSignal): Promise<void>;
  clear(): Promise<void>;
  readonly currentStamp?: ReaderStamp | null;
  readonly currentGuard?: ReaderMutationGuard | null;
  mutate?(update: (state: StoredReaderState, stamp?: ReaderStamp) => StoredReaderState | null, signal?: AbortSignal, epoch?: string): Promise<StoredReaderState | null>;
  mutateAcknowledged?(update: (state: StoredReaderState, stamp?: ReaderStamp) => StoredReaderState | null, signal?: AbortSignal, epoch?: string, expected?: ReaderMutationGuard): Promise<AcknowledgedReaderMutation | null>;
  subscribe?(listener: (stamp: ReaderStamp) => void): () => void;
}

export class ReaderStateRepository {
  private readonly backend: ReaderStateBackend;
  private readonly defaultTranslationID: string;

  constructor(backend: ReaderStateBackend, defaultTranslationID = "fixture-66") {
    this.backend = backend;
    this.defaultTranslationID = defaultTranslationID;
  }
  get currentStamp(): ReaderStamp | null { return this.backend.currentStamp ?? null; }
  get currentGuard(): ReaderMutationGuard | null { return this.backend.currentGuard ?? null; }
  async mutateAcknowledged(update: (state: StoredReaderState, stamp?: ReaderStamp) => StoredReaderState | null,
    signal?: AbortSignal, epoch?: string, expected?: ReaderMutationGuard): Promise<{ state: StoredReaderState; before: ReaderMutationGuard | null; after: ReaderMutationGuard | null } | null> {
    // Legacy test/storage adapters can acknowledge values, but cannot authorize
    // a guarded bookmark or Undo without a durable source receipt.
    if (!this.backend.mutateAcknowledged) {
      if (expected) throw new ReaderStorageConflict("INTERRUPTED");
      const state = await this.mutate(update, signal, epoch);
      return state ? { state, before: null, after: null } : null;
    }
    try { return await this.backend.mutateAcknowledged(update, signal, epoch, expected); }
    catch (error) {
      if (signal?.aborted || error instanceof ReaderStorageConflict && error.code === "INTERRUPTED") throw new ReaderStorageConflict("INTERRUPTED");
      if (error instanceof ReaderStorageConflict) {
        if (error.code === "LIMIT") throw error;
        throw new ReaderStateStorageError(error.code === "STORAGE" ? "READER_STATE_UNAVAILABLE" : "READER_STATE_CORRUPT");
      }
      if (error instanceof LocalProfileError || error instanceof ReaderStateStorageError) throw error;
      throw new ReaderStateStorageError("READER_STATE_UNAVAILABLE");
    }
  }
  subscribe(listener: (stamp: ReaderStamp) => void): () => void { return this.backend.subscribe?.(listener) ?? (() => undefined); }
  async mutate(update: (state: StoredReaderState, stamp?: ReaderStamp) => StoredReaderState | null, signal?: AbortSignal, epoch?: string): Promise<StoredReaderState | null> {
    if (signal?.aborted) throw new ReaderStorageConflict("INTERRUPTED");
    try {
      if (this.backend.mutate) return await this.backend.mutate(update, signal, epoch);
      const load = await this.load();
      if (load.kind === "rejected") throw new ReaderStateStorageError(load.code);
      const next = update(load.kind === "ready" ? load.state : defaultReaderState());
      if (next) await this.save(next, signal); return next;
    } catch (error) {
      if (signal?.aborted || error instanceof ReaderStorageConflict && error.code === "INTERRUPTED") throw new ReaderStorageConflict("INTERRUPTED");
      if (error instanceof ReaderStorageConflict) {
        if (error.code === "LIMIT") throw error;
        throw new ReaderStateStorageError(error.code === "STORAGE" ? "READER_STATE_UNAVAILABLE" : "READER_STATE_CORRUPT");
      }
      if (error instanceof LocalProfileError || error instanceof ReaderStateStorageError) throw error;
      throw new ReaderStateStorageError("READER_STATE_UNAVAILABLE");
    }
  }

  async load(): Promise<ReaderStateLoadResult> {
    let value: unknown;
    try {
      value = await this.backend.read();
    } catch {
      return { kind: "rejected", code: "READER_STATE_UNAVAILABLE" };
    }
    try {
      const state = decodeStoredReaderState(value);
      return state ? { kind: "ready", state } : { kind: "missing" };
    } catch { return { kind: "rejected", code: "READER_STATE_CORRUPT" }; }
  }

  async save(state: StoredReaderState, signal?: AbortSignal): Promise<void> {
    if (signal?.aborted) throw new Error("Reader state write cancelled");
    const value = encodeStoredReaderState(state, this.defaultTranslationID);
    try {
      await this.backend.write(value, signal);
    } catch (error) {
      if (signal?.aborted) throw new Error("Reader state write cancelled");
      if (error instanceof ReaderStorageConflict && error.code === "LIMIT") throw error;
      throw new ReaderStateStorageError("READER_STATE_UNAVAILABLE");
    }
  }

  async clear(): Promise<void> {
    try {
      await this.backend.clear();
    } catch {
      throw new ReaderStateStorageError("READER_STATE_UNAVAILABLE");
    }
  }
}

export function createIndexedDBReaderStateRepository(defaultTranslationID = "fixture-66"): ReaderStateRepository {
  return new ReaderStateRepository(new IndexedDBReaderStateBackend(globalThis.indexedDB, defaultTranslationID), defaultTranslationID);
}

export async function eraseWebReaderLocalData<FirstLaunch>(
  repository: ReaderStateRepository,
  controls: {
    invalidatePendingOperations: () => void;
    waitForPendingWrites: () => Promise<void>;
    discardInMemoryCorpus: () => Promise<void> | void;
    loadFirstLaunch: () => Promise<FirstLaunch>;
  },
): Promise<{ state: StoredReaderState; firstLaunch: FirstLaunch }> {
  controls.invalidatePendingOperations();
  await controls.waitForPendingWrites();
  await repository.clear();
  await controls.discardInMemoryCorpus();
  const firstLaunch = await controls.loadFirstLaunch();
  return { state: defaultReaderState(), firstLaunch };
}

export type ReaderSessionRestoration =
  | {
    kind: "ready";
    passage: FixturePassage;
    state: StoredReaderState;
    resetCorruptStorage: boolean;
  }
  | {
    kind: "unavailable";
    code: string;
    state: StoredReaderState;
  };

export type ReaderTargetOpenResult =
  | { kind: "ready"; passage: FixturePassage }
  | { kind: "unavailable"; code: string };

export async function openReaderTargetInTranslation(
  library: SignedFixtureTranslationLibrary,
  translationID: FixtureTranslationID,
  target: FixturePassageTarget,
): Promise<ReaderTargetOpenResult> {
  try {
    const passage = translationID === library.activeTranslationID
      ? library.open(target)
      : await library.select(translationID, target);
    return { kind: "ready", passage };
  } catch (error) {
    return {
      kind: "unavailable",
      code: error instanceof FixtureLoadError ? error.code : "DELIVERY_FAILED",
    };
  }
}

export async function restoreReaderSession(
  library: SignedFixtureTranslationLibrary,
  loadResult: ReaderStateLoadResult,
  explicitTarget?: FixturePassageTarget,
  defaultTranslationID: FixtureTranslationID = "fixture-66",
): Promise<ReaderSessionRestoration> {
  const storedState = loadResult.kind === "ready" ? loadResult.state : defaultReaderState();
  const target = explicitTarget
    ?? storedState.resume?.target
    ?? { bookID: "GEN", chapter: 1, verse: 1 };
  const availableTranslationIDs = new Set<string>(library.availableTranslations.map(({ id }) => id));
  const savedTranslationID = storedState.resume?.translationID;
  const historicalFixtureIDs = new Set(["fixture-66", "web-fixture", "bsb-fixture"]);
  if (savedTranslationID && !availableTranslationIDs.has(savedTranslationID) && !historicalFixtureIDs.has(savedTranslationID)) {
    return { kind: "unavailable", code: "TRANSLATION_UNAVAILABLE", state: storedState };
  }
  const translationID = savedTranslationID && availableTranslationIDs.has(savedTranslationID)
    ? savedTranslationID as FixtureTranslationID
    : defaultTranslationID;
  const opened = await openReaderTargetInTranslation(library, translationID, target);
  if (opened.kind === "ready") {
    const restoredState = storedState.resume && storedState.resume.translationID !== translationID
      ? {
        ...storedState,
        resume: { ...storedState.resume, translationID },
      }
      : storedState;
    return {
      kind: "ready",
      passage: opened.passage,
      state: restoredState,
      resetCorruptStorage: loadResult.kind === "rejected"
        && loadResult.code === "READER_STATE_CORRUPT",
    };
  }
  return { ...opened, state: storedState };
}

export async function prepareLatestReaderRestoration(
  library: SignedFixtureTranslationLibrary,
  initialLoad: ReaderStateLoadResult,
  controls: { state: () => StoredReaderState; isCurrent: () => boolean },
  explicitTarget?: FixturePassageTarget,
  defaultTranslationID: FixtureTranslationID = "fixture-66",
): Promise<{ sourceState: StoredReaderState; restoration: ReaderSessionRestoration } | null> {
  while (controls.isCurrent()) {
    const sourceState = controls.state();
    const latestLoad: ReaderStateLoadResult = initialLoad.kind === "rejected"
      ? initialLoad : { kind: "ready", state: sourceState };
    const restoration = await restoreReaderSession(library, latestLoad, explicitTarget, defaultTranslationID);
    if (!controls.isCurrent()) return null;
    // A profile import or completed reset can change records while an edition
    // is opening. Retry from those records rather than publishing the old resume.
    if (controls.state() === sourceState) return { sourceState, restoration };
  }
  return null;
}
