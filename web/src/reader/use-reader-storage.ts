import { useEffect, useRef, useState } from "react";
import { createIndexedDBReaderStateRepository, defaultReaderState, ReaderStateStorageError, stateByChangingReaderPresentation, type ReaderPresentationChange, type ReaderStateRepository, type StoredReaderState } from "../reader-state.ts";
import type { FixturePassage } from "../fixture-reader.ts";
import { exportLocalProfile, isPortableLocalProfile, LocalProfileError, serializeLocalProfile, stateByImportingProfile, type PortableLocalProfile } from "../local-profile.ts";
import type { ProfileReference } from "../local-profile.ts";
import { stateBySettingVerseHighlights, type HighlightColor } from "../verse-highlights.ts";
import { stateByUpdatingSavedVerses, type SavedVerseMutation } from "../saved-verses.ts";
import { stateBySettingReadingPlace, stateByRemovingReadingPlace } from "../reading-places.ts";
import { ReaderStorageConflict } from "../reader-storage.ts";
import { sameReaderMutationGuard, type ReaderMutationGuard, type ReaderStamp } from "../reader-storage.ts";
import { advancedReadingPlaceUndo, stateByChangingReadingPlace, type ReadingPlaceIntent, type ReadingPlaceUndo } from "../reading-place-mutations.ts";

export function useReaderStorage(defaultTranslationID: string, onExternalReset?: () => void) {
  const [storedReaderState, setStoredReaderState] = useState<StoredReaderState>(defaultReaderState());
  const [readerStateCode, setReaderStateCode] = useState<string | null>(null);
  const storedReaderStateRef = useRef<StoredReaderState>(defaultReaderState());
  const repositoryRef = useRef<ReaderStateRepository | null>(null);
  const saveQueueRef = useRef<Promise<void>>(Promise.resolve());
  const localDataResetInProgressRef = useRef(false);
  const profileStorageBlockedRef = useRef(true);
  const [profileStorageBlocked, setProfileStorageBlocked] = useState(true);
  const exportedBackupRef = useRef<string | null>(null);
  const presentationRevisionRef = useRef(0);
  const failedRetryStampRef = useRef<ReaderStamp | null>(null);
  const [readingPlaceUndo, publishReadingPlaceUndo] = useState<ReadingPlaceUndo | null>(null);
  const readingPlaceUndoRef = useRef<ReadingPlaceUndo | null>(null);
  const setReadingPlaceUndo = (undo: ReadingPlaceUndo | null) => { readingPlaceUndoRef.current = undo; publishReadingPlaceUndo(undo); };
  const externalResetRef = useRef(onExternalReset); externalResetRef.current = onExternalReset;
  if (!repositoryRef.current) repositoryRef.current = createIndexedDBReaderStateRepository(defaultTranslationID);
  const setProfileStorageAccess = (blocked: boolean) => {
    profileStorageBlockedRef.current = blocked;
    setProfileStorageBlocked(blocked);
  };
  const serializeOperation = <T,>(operation: () => Promise<T>): Promise<T> => {
    const result = saveQueueRef.current.catch(() => undefined).then(operation);
    saveQueueRef.current = result.then(() => undefined, () => undefined);
    return result;
  };
  const updateStoredReaderState = (
    update: (current: StoredReaderState) => StoredReaderState | null,
    persist = true,
    signal?: AbortSignal,
    retainFailedChanges = true,
    expectedStamp?: ReaderStamp,
    acknowledgement?: { expected?: ReaderMutationGuard | (() => ReaderMutationGuard | null); resumeOnly?: boolean; accepted?: (after: ReaderMutationGuard) => void },
  ): Promise<boolean> => {
    if (localDataResetInProgressRef.current) return Promise.resolve(false);
    if (!persist) {
      const next = update(storedReaderStateRef.current);
      if (!next) return Promise.resolve(false);
      storedReaderStateRef.current = next;
      setStoredReaderState(next);
      return Promise.resolve(true);
    }
    const sourceEpoch = repositoryRef.current!.currentStamp?.epoch;
    if (!sourceEpoch) {
      if (!profileStorageBlockedRef.current) setReaderStateCode("READER_STATE_CORRUPT");
      return Promise.resolve(false);
    }
    return serializeOperation(async () => {
      if (localDataResetInProgressRef.current || signal?.aborted || profileStorageBlockedRef.current) return false;
      // Compute at our turn in the shared queue, so a newer import or navigation
      // cannot be overwritten by a snapshot taken before it completed.
      let next: StoredReaderState | null = null, sourceStamp: ReaderStamp | undefined;
      try {
        const expected = typeof acknowledgement?.expected === "function" ? acknowledgement.expected() : acknowledgement?.expected;
        if (acknowledgement?.expected && !expected) throw new ReaderStorageConflict("INTERRUPTED");
        const receipt = await repositoryRef.current!.mutateAcknowledged((durable, stamp) => {
          if (expectedStamp && (!stamp || stamp.epoch !== expectedStamp.epoch || stamp.version !== expectedStamp.version)) throw new ReaderStorageConflict("INTERRUPTED");
          sourceStamp = stamp;
          const retained = storedReaderStateRef.current;
          const retryStamp = failedRetryStampRef.current;
          const sameSource = retryStamp && stamp && retryStamp.epoch === stamp.epoch && retryStamp.version === stamp.version;
          const current = sameSource || JSON.stringify(durable) === JSON.stringify(retained) ? retained : durable;
          if (current === durable && current !== retained) {
            storedReaderStateRef.current = durable;
            setStoredReaderState((visible) => ({ ...durable, presentation: visible.presentation }));
          }
          next = update(current); return next;
        }, signal, sourceEpoch, expected ?? undefined);
        if (!receipt) return false;
        if (localDataResetInProgressRef.current || signal?.aborted) return false;
        const committed = receipt.state;
        setReadingPlaceUndo(advancedReadingPlaceUndo(readingPlaceUndoRef.current, receipt, acknowledgement?.resumeOnly === true));
        if (receipt.after) acknowledgement?.accepted?.(receipt.after);
        storedReaderStateRef.current = committed;
        setStoredReaderState((current) => ({ ...committed, presentation: current.presentation }));
        failedRetryStampRef.current = null;
        setReaderStateCode(null);
        return true;
      } catch (error) {
        if (localDataResetInProgressRef.current || signal?.aborted) return false;
        // Backend failures retain the existing retry behavior; records are
        // shown as saved only after acknowledgment. Invalid or oversized
        // candidates must never become a later retried snapshot.
        if (error instanceof ReaderStorageConflict && error.code === "INTERRUPTED") {
          // Transactions remain authoritative without BroadcastChannel. Refresh
          // the stamp and cancel signed Reader work if another tab erased data.
          const loaded = await repositoryRef.current!.load();
          if (!sameReaderMutationGuard(readingPlaceUndoRef.current?.expectedSource ?? null, repositoryRef.current!.currentGuard)) setReadingPlaceUndo(null);
          if (sourceEpoch && repositoryRef.current!.currentStamp?.epoch !== sourceEpoch) externalResetRef.current?.();
          if (loaded.kind !== "rejected") {
            const latest = loaded.kind === "ready" ? loaded.state : defaultReaderState();
            storedReaderStateRef.current = latest; setStoredReaderState(latest);
          }
          return false;
        }
        if (next && retainFailedChanges && error instanceof ReaderStateStorageError && error.code === "READER_STATE_UNAVAILABLE") {
          storedReaderStateRef.current = next;
          failedRetryStampRef.current = sourceStamp ?? null;
        }
        // Explicit record actions surface domain validation through their own
        // error panels; navigation/display keep the established retry status.
        if (error instanceof LocalProfileError && !retainFailedChanges) throw error;
        setReaderStateCode(error instanceof ReaderStorageConflict && error.code === "LIMIT" ? "PROFILE_SYNC_LIMIT"
          : error instanceof LocalProfileError ? "LOCAL_PROFILE_LIMIT"
          : error instanceof ReaderStateStorageError ? error.code : "READER_STATE_UNAVAILABLE");
        return false;
      }
    });
  };
  const queueSave = (next: StoredReaderState, source: ReaderStamp, signal?: AbortSignal) => updateStoredReaderState(() => next, true, signal, true, source);
  const exportProfile = (defaultTranslationID: string): Promise<string> => serializeOperation(async () => {
    if (localDataResetInProgressRef.current) throw new LocalProfileError("Local data is being erased. Try again after the reset finishes.");
    if (profileStorageBlockedRef.current) throw new LocalProfileError("Existing local storage could not be read safely. Import and replacement are unavailable until you explicitly reset local data.");
    const previousStamp = repositoryRef.current!.currentStamp, presentationRevision = presentationRevisionRef.current;
    const loaded = await repositoryRef.current!.load(), stamp = repositoryRef.current!.currentStamp;
    if (localDataResetInProgressRef.current) throw new LocalProfileError("Local data is being erased. No profile was exported.");
    if (loaded.kind === "rejected") {
      setReaderStateCode(loaded.code);
      throw new LocalProfileError("Existing local storage could not be read safely. No profile was exported; previous records are kept.");
    }
    if (previousStamp && stamp && previousStamp.epoch !== stamp.epoch) externalResetRef.current?.();
    const failed = failedRetryStampRef.current;
    const sameFailedSource = failed && stamp && failed.epoch === stamp.epoch && failed.version === stamp.version;
    const current = sameFailedSource ? storedReaderStateRef.current : loaded.kind === "ready" ? loaded.state : defaultReaderState();
    if (!sameFailedSource) {
      failedRetryStampRef.current = null; storedReaderStateRef.current = current;
      setStoredReaderState((visible) => ({ ...current,
        presentation: presentationRevision === presentationRevisionRef.current ? current.presentation : visible.presentation }));
    }
    if (!stamp) setReaderStateCode("READER_STATE_CORRUPT");
    const text = serializeLocalProfile(exportLocalProfile(current, defaultTranslationID));
    exportedBackupRef.current = text;
    return text;
  });
  const importProfile = (incoming: PortableLocalProfile, mode: "merge" | "replace", defaultTranslationID: string): Promise<void> => {
    if (!isPortableLocalProfile(incoming)) return Promise.reject(new LocalProfileError("Invalid profile. Your local profile has not changed."));
    const presentationRevision = presentationRevisionRef.current;
    const sourceEpoch = repositoryRef.current!.currentStamp?.epoch;
    if (!sourceEpoch) return Promise.reject(new LocalProfileError("Existing local storage could not be verified safely. Your previous profile is kept; explicit local-data erase can recover storage."));
    return serializeOperation(async () => {
      if (localDataResetInProgressRef.current) throw new LocalProfileError("Local data is being erased. No profile was imported.");
      if (profileStorageBlockedRef.current) throw new LocalProfileError("Existing local storage could not be read safely. No profile was imported. Use the explicit local-data reset to recover storage.");
      let next: StoredReaderState | null;
      try {
        next = await repositoryRef.current!.mutate((current) => {
          if (mode === "replace" && exportedBackupRef.current !== serializeLocalProfile(exportLocalProfile(current, defaultTranslationID))) {
            throw new LocalProfileError("Export your current profile again before replacing it; local records have changed since the backup.");
          }
          return stateByImportingProfile(current, incoming, mode, defaultTranslationID);
        }, undefined, sourceEpoch);
        if (!next) throw new LocalProfileError("No profile was imported.");
      } catch (error) {
        if (error instanceof LocalProfileError) throw error;
        if (error instanceof ReaderStorageConflict && error.code === "LIMIT") {
          setReaderStateCode("PROFILE_SYNC_LIMIT");
          throw new LocalProfileError("Encrypted sync data would exceed supported limits. No profile was imported; previous local records and pending encrypted copies are kept.");
        }
        setReaderStateCode(error instanceof ReaderStateStorageError ? error.code : "READER_STATE_UNAVAILABLE");
        throw new LocalProfileError("The profile could not be saved on this device. Your previous profile has not changed.");
      }
      if (localDataResetInProgressRef.current) throw new LocalProfileError("Local data is being erased. The import was not reported as complete.");
      storedReaderStateRef.current = next;
      setReadingPlaceUndo(null);
      failedRetryStampRef.current = null;
      setStoredReaderState((visible) => ({ ...next, presentation: presentationRevision === presentationRevisionRef.current ? next.presentation : visible.presentation }));
      exportedBackupRef.current = null;
      setReaderStateCode(null);
    });
  };

  useEffect(() => repositoryRef.current!.subscribe((stamp) => {
    const current = repositoryRef.current!.currentStamp;
    if (current?.epoch === stamp.epoch && current.version === stamp.version) return;
    const presentationRevision = presentationRevisionRef.current;
    if (current && current.epoch !== stamp.epoch) externalResetRef.current?.();
    void serializeOperation(async () => {
      if (localDataResetInProgressRef.current) return;
      const loaded = await repositoryRef.current!.load();
      if (!sameReaderMutationGuard(readingPlaceUndoRef.current?.expectedSource ?? null, repositoryRef.current!.currentGuard)) setReadingPlaceUndo(null);
      if (loaded.kind === "rejected") { setReaderStateCode(loaded.code); return; }
      const next = loaded.kind === "ready" ? loaded.state : defaultReaderState();
      // A same-version failed candidate keeps its established retry behavior.
      const failed = failedRetryStampRef.current;
      if (failed && failed.epoch === stamp.epoch && failed.version === stamp.version) return;
      failedRetryStampRef.current = null; storedReaderStateRef.current = next;
      setStoredReaderState((visible) => ({ ...next,
        presentation: presentationRevision === presentationRevisionRef.current ? next.presentation : visible.presentation }));
    });
  }), []);

  useEffect(() => {
    const { presentation } = storedReaderState;
    const root = document.documentElement;
    root.dataset.readerTextSize = presentation.textSize;
    root.dataset.readerTypeTreatment = presentation.typeTreatment;
    root.dataset.readerLineSpacing = presentation.lineSpacing;
    root.dataset.readerMeasure = presentation.readingMeasure;
    root.dataset.readerAppearance = presentation.appearance;
  }, [storedReaderState.presentation]);

  const updatePresentation = (change: ReaderPresentationChange) => {
    const revision = ++presentationRevisionRef.current;
    setStoredReaderState((current) => stateByChangingReaderPresentation(current, change));
    // The selected field is intent; other visible fields may be stale in another
    // tab. Merge into fresh durable state, then publish its acknowledged fields.
    void updateStoredReaderState((current) => stateByChangingReaderPresentation(current, change)).then(() => {
      if (presentationRevisionRef.current === revision) {
        setStoredReaderState((current) => ({ ...current, presentation: storedReaderStateRef.current.presentation }));
      }
    });
  };
  const updateHighlights = (references: readonly ProfileReference[], color: HighlightColor | null, defaultTranslationID: string) =>
    updateStoredReaderState((current) => stateBySettingVerseHighlights(current, references, color, defaultTranslationID), true, undefined, false);
  const updateSavedVerses = (mutation: SavedVerseMutation, defaultTranslationID: string) =>
    updateStoredReaderState((current) => stateByUpdatingSavedVerses(current, mutation, defaultTranslationID), true, undefined, false);
  const setReadingPlace = (slot: number, reference: ProfileReference, defaultTranslationID: string, replacing: ProfileReference | null = null) =>
    updateStoredReaderState((current) => stateBySettingReadingPlace(current, slot, reference, defaultTranslationID, replacing), true, undefined, false);
  const removeReadingPlace = (slot: number, reference: ProfileReference, defaultTranslationID: string) =>
    updateStoredReaderState((current) => stateByRemovingReadingPlace(current, slot, reference, defaultTranslationID), true, undefined, false);
  const prepareReadingPlace = (slot: number, before: ProfileReference | null, after: ProfileReference | null): ReadingPlaceIntent | null => {
    const source = repositoryRef.current!.currentGuard;
    return source ? structuredClone({ slot, before, after, source }) : null;
  };
  const changeReadingPlace = (intent: ReadingPlaceIntent, defaultTranslationID: string) =>
    updateStoredReaderState((current) => stateByChangingReadingPlace(current, intent, defaultTranslationID), true, undefined, false, intent.source, {
      expected: intent.source, accepted: (after) => {
        if (intent.before) setReadingPlaceUndo({ id: crypto.randomUUID(), slot: intent.slot,
          before: structuredClone(intent.before), after: structuredClone(intent.after), expectedSource: after });
      },
    });
  const undoReadingPlace = (id: string, defaultTranslationID: string): Promise<boolean> => {
    const undo = readingPlaceUndoRef.current;
    if (!undo || undo.id !== id) return Promise.resolve(false);
    return updateStoredReaderState((current) => {
      if (readingPlaceUndoRef.current?.id !== id) throw new ReaderStorageConflict("INTERRUPTED");
      return stateBySettingReadingPlace(current, undo.slot, undo.before, defaultTranslationID, undo.after);
    }, true, undefined, false, undefined, {
      expected: () => readingPlaceUndoRef.current?.id === id ? readingPlaceUndoRef.current.expectedSource : null,
    });
  };
  useEffect(() => {
    if (!readingPlaceUndo) return;
    const timer = setTimeout(() => { if (readingPlaceUndoRef.current?.id === readingPlaceUndo.id) setReadingPlaceUndo(null); }, 12_000);
    return () => clearTimeout(timer);
  }, [readingPlaceUndo?.id]);
  return { storedReaderState, setStoredReaderState, storedReaderStateRef, readerStateCode,
    setReaderStateCode, repositoryRef, saveQueueRef, localDataResetInProgressRef,
    profileStorageBlocked, setProfileStorageAccess, exportProfile, importProfile,
    queueSave, updateStoredReaderState, updatePresentation, updateHighlights, updateSavedVerses, setReadingPlace, removeReadingPlace,
    readingPlaceUndo, prepareReadingPlace, changeReadingPlace, undoReadingPlace };
}
