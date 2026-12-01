import { useState } from "react";
import { FixtureLoadError, type FixturePassage } from "../fixture-reader.ts";
import { eraseWebReaderLocalData, ReaderStateStorageError } from "../reader-state.ts";
import type { LocalDataResetResult } from "../privacy-support-view.tsx";
import { clearAppStoreHintPreference } from "../app-store-hint.tsx";
import { defaultTarget, BUNDLED_TRANSLATION_ID } from "./model.ts";
import type { ReaderSession } from "./use-reader-session.ts";

export function useReaderReset(session: ReaderSession) {
  const [localDataResetCode, setLocalDataResetCode] = useState<string | null>(null);
  const [lastResetResult, setLastResetResult] = useState<LocalDataResetResult | null>(null);
  const { libraryRef, intendedTranslationIDRef, readerOperationRef, setState, setTranslationSwitch, storage, focus } = session;
  const { localDataResetInProgressRef, repositoryRef, saveQueueRef, storedReaderStateRef,
    setStoredReaderState, setReaderStateCode } = storage;
  const { setSearchOpen, setPassageHeadingFocusRequested } = focus;
  const eraseAllLocalData = async (): Promise<LocalDataResetResult> => {
    if (localDataResetInProgressRef.current) {
      return { succeeded: false, code: "LOCAL_DATA_RESET_IN_PROGRESS" };
    }
    localDataResetInProgressRef.current = true;
    setLocalDataResetCode(null);
    setLastResetResult(null);
    let didDiscardCorpus = false;
    try {
      const retainedLibrary = libraryRef.current;
      if (!retainedLibrary) throw new FixtureLoadError("CORPUS_LIFECYCLE_UNAVAILABLE");
      let firstLaunchPassage: FixturePassage | null = null;
      const reset = await eraseWebReaderLocalData(repositoryRef.current!, {
        invalidatePendingOperations: () => {
          libraryRef.current?.cancelPendingSelection();
          readerOperationRef.current!.cancelPending();
          setSearchOpen(false);
          setPassageHeadingFocusRequested(false);
          setTranslationSwitch({ kind: "idle" });
        },
        waitForPendingWrites: async () => {
          await saveQueueRef.current.catch(() => undefined);
          clearAppStoreHintPreference();
        },
        discardInMemoryCorpus: async () => {
          didDiscardCorpus = true;
          firstLaunchPassage = await retainedLibrary.eraseAllLocalData(defaultTarget);
        },
        loadFirstLaunch: async () => {
          const passage = firstLaunchPassage;
          if (
            !passage
            || passage.translation.identity !== BUNDLED_TRANSLATION_ID
            || passage.target.bookID !== "GEN"
            || passage.target.chapter !== 1
            || passage.target.verse !== 1
          ) {
            throw new FixtureLoadError("PASSAGE_TARGET_STALE");
          }
          return { library: retainedLibrary, passage };
        },
      });
      libraryRef.current = reset.firstLaunch.library;
      intendedTranslationIDRef.current = BUNDLED_TRANSLATION_ID;
      storedReaderStateRef.current = reset.state;
      setStoredReaderState(reset.state);
      storage.setProfileStorageAccess(false);
      setReaderStateCode(null);
      setState({ kind: "ready", passage: reset.firstLaunch.passage });
      window.history.replaceState(null, "", reset.firstLaunch.passage.route);
      setLastResetResult({ succeeded: true });
      return { succeeded: true };
    } catch (error) {
      const code = error instanceof ReaderStateStorageError || error instanceof FixtureLoadError
        ? error.code
        : "LOCAL_DATA_RESET_FAILED";
      if (didDiscardCorpus) {
        setState({ kind: "unavailable", recoveryPassage: null, code });
      } else if (error instanceof ReaderStateStorageError) {
        setReaderStateCode(error.code);
      }
      setLocalDataResetCode(code);
      setLastResetResult({ succeeded: false, code });
      return { succeeded: false, code };
    } finally {
      localDataResetInProgressRef.current = false;
    }
  };

  return { localDataResetCode, lastResetResult, eraseAllLocalData };
}
export type ReaderReset = ReturnType<typeof useReaderReset>;
