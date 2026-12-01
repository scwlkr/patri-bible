import { useCallback, useEffect, useRef, useState } from "react";
import { FixtureLoadError, type FixturePassage, type FixturePassageTarget, type FixtureTranslationID, type SignedFixtureTranslationLibrary } from "../fixture-reader.ts";
import { loadApprovedProductionTranslationLibrary } from "../production-reader.ts";
import { prepareLatestReaderRestoration } from "../reader-state.ts";
import { activateSearchResult } from "../search-focus.ts";
import { LatestReaderOperationCoordinator } from "../reader-operation.ts";
import { defaultTarget, BUNDLED_TRANSLATION_ID, type ReaderState, type TranslationSwitchState } from "./model.ts";
import { targetRequestForURL, openTarget, stateWithPassage } from "./targets.ts";
import { useReaderStorage } from "./use-reader-storage.ts";
import { useReaderFocus } from "./use-reader-focus.ts";
import { LocalProfileError, type ProfileReference } from "../local-profile.ts";
import { openProfileReferenceSafely, type ProfileReferenceOpenResult } from "../profile-reference-open.ts";
import { readVisibleReaderEditionChapter } from "../reader-edition-read.ts";

export function useReaderSession(onSearchRequested?: () => void) {
  const [state, setState] = useState<ReaderState>({ kind: "loading" });
  const visibleReaderStateRef = useRef(state); visibleReaderStateRef.current = state;
  const [translationSwitch, setTranslationSwitch] = useState<TranslationSwitchState>({ kind: "idle" });
  const libraryRef = useRef<SignedFixtureTranslationLibrary | null>(null);
  const intendedTranslationIDRef = useRef<FixtureTranslationID>(BUNDLED_TRANSLATION_ID);
  const readerOperationRef = useRef<LatestReaderOperationCoordinator | null>(null);
  if (!readerOperationRef.current) readerOperationRef.current = new LatestReaderOperationCoordinator();
  const pendingProfileReferenceRef = useRef<{ cancel: () => void } | null>(null);
  const storage = useReaderStorage(BUNDLED_TRANSLATION_ID, () => {
    libraryRef.current?.cancelPendingSelection(); readerOperationRef.current!.cancelPending();
  });
  const { storedReaderStateRef, setStoredReaderState, setReaderStateCode, repositoryRef,
    localDataResetInProgressRef, updateStoredReaderState, setProfileStorageAccess } = storage;
  const focus = useReaderFocus(state, onSearchRequested);
  const { setSearchOpen, setPassageHeadingFocusRequested } = focus;
  const persistPassage = async (passage: FixturePassage, signal: AbortSignal) => {
    await updateStoredReaderState((current) => stateWithPassage(current, passage), true, signal, true, undefined, { resumeOnly: true });
    if (!signal.aborted) intendedTranslationIDRef.current = passage.translation.identity as FixtureTranslationID;
  };

  useEffect(() => {
    let active = true;
    const repository = repositoryRef.current!;
    const storagePromise = repository.load().then((loadResult) => {
      if (!active || localDataResetInProgressRef.current) return loadResult;
      // Personal records remain available even when the Bible library fails.
      // Only the storage read itself may unlock import/export.
      setProfileStorageAccess(loadResult.kind === "rejected");
      if (loadResult.kind === "rejected") setReaderStateCode(loadResult.code);
      if (loadResult.kind === "ready") {
        storedReaderStateRef.current = loadResult.state;
        setStoredReaderState(loadResult.state);
        if (!repository.currentStamp) setReaderStateCode("READER_STATE_CORRUPT");
      }
      return loadResult;
    });
    void Promise.all([
      loadApprovedProductionTranslationLibrary(),
      storagePromise,
    ]).then(async ([library, loadResult]) => {
      const request = targetRequestForURL(window.location.href);
      while (active && !localDataResetInProgressRef.current) {
        const prepared = await prepareLatestReaderRestoration(
          library, loadResult,
          { state: () => storedReaderStateRef.current, isCurrent: () => active && !localDataResetInProgressRef.current },
          request.kind === "explicit" ? request.target : undefined,
          BUNDLED_TRANSLATION_ID,
        );
        if (!prepared) return;
        const { restoration, sourceState } = prepared;
        if (restoration.kind === "ready" && loadResult.kind !== "rejected" && repository.currentStamp) {
          let sourceStillCurrent = false;
          await updateStoredReaderState((current) => {
            // Recheck at our turn in the write queue, after any earlier import.
            if (current !== sourceState) return null;
            sourceStillCurrent = true;
            return stateWithPassage(current, restoration.passage);
          }, true, undefined, true, undefined, { resumeOnly: true });
          if (!active || localDataResetInProgressRef.current) return;
          if (!sourceStillCurrent) {
            if (storedReaderStateRef.current === sourceState) return;
            continue;
          }
        }
        // Valid Reader bytes can still be verified/read/exported when optional
        // coordination is corrupt. Never publish a synthetic saved snapshot or
        // let a newer import/reset lose ownership while restoring read-only.
        if (restoration.kind === "ready" && loadResult.kind === "ready" && !repository.currentStamp) {
          if (!active || localDataResetInProgressRef.current) return;
          if (storedReaderStateRef.current !== sourceState) continue;
          setReaderStateCode("READER_STATE_CORRUPT");
        }
        libraryRef.current = library;
        const savedEdition = restoration.state.resume?.translationID;
        intendedTranslationIDRef.current = (savedEdition && library.availableTranslations.some(({ id }) => id === savedEdition)
          ? savedEdition as FixtureTranslationID : undefined)
          ?? (restoration.kind === "ready"
            ? restoration.passage.translation.identity as FixtureTranslationID
            : BUNDLED_TRANSLATION_ID);
        if (restoration.kind === "ready") {
          setState({ kind: "ready", passage: restoration.passage });
          if (request.kind === "resume") {
            window.history.replaceState(null, "", restoration.passage.route);
          }
          return;
        }
        let recoveryPassage: FixturePassage | null = null;
        try {
          recoveryPassage = library.open({ bookID: "GEN", chapter: 1 });
        } catch {
          // The exact saved state remains unavailable; recovery navigation may also be unavailable.
        }
        setState({ kind: "unavailable", recoveryPassage, code: restoration.code });
        return;
      }
    }).catch((error: unknown) => {
      if (!active) return;
      setState({
        kind: "unavailable",
        recoveryPassage: null,
        code: error instanceof FixtureLoadError ? error.code : "DELIVERY_FAILED",
      });
    });
    return () => {
      active = false;
    };
  }, []);

  useEffect(() => {
    const handlePopState = () => {
      if (localDataResetInProgressRef.current) return;
      const library = libraryRef.current;
      if (!library) return;
      library.cancelPendingSelection();
      setSearchOpen(false);
      setPassageHeadingFocusRequested(false);
      setTranslationSwitch({ kind: "idle" });
      const request = targetRequestForURL(window.location.href);
      const target = request.kind === "explicit"
        ? request.target
        : storedReaderStateRef.current.resume?.target ?? defaultTarget;
      void readerOperationRef.current!.run(
        () => openTarget(library, intendedTranslationIDRef.current, target),
        async (next, isCurrent, signal) => {
          if (next.kind === "ready") await persistPassage(next.passage, signal);
          if (!isCurrent() || localDataResetInProgressRef.current) return;
          setState(next);
        },
      );
    };
    window.addEventListener("popstate", handlePopState);
    return () => window.removeEventListener("popstate", handlePopState);
  }, []);

  const navigateTarget = async (
    target: FixturePassageTarget,
    translationID: FixtureTranslationID = intendedTranslationIDRef.current,
  ): Promise<boolean> => {
    if (localDataResetInProgressRef.current) return false;
    const library = libraryRef.current;
    if (!library) return false;
    library.cancelPendingSelection();
    setSearchOpen(false);
    setPassageHeadingFocusRequested(false);
    setTranslationSwitch({ kind: "idle" });
    let didOpen = false;
    const didCommit = await readerOperationRef.current!.run(
      () => openTarget(library, translationID, target),
      async (next, isCurrent, signal) => {
        if (next.kind === "ready") await persistPassage(next.passage, signal);
        if (!isCurrent() || localDataResetInProgressRef.current) return;
        setState(next);
        if (next.kind !== "ready") return;
        window.history.pushState(null, "", next.passage.route);
        didOpen = true;
      },
    );
    return didCommit && didOpen;
  };

  const navigate = (target: FixturePassageTarget) => {
    void navigateTarget(target).then((didOpen) => {
      if (didOpen) window.scrollTo(0, 0);
    });
  };

  const switchTranslation = async (translationID: FixtureTranslationID) => {
    if (localDataResetInProgressRef.current) return;
    const library = libraryRef.current;
    const currentPassage = state.kind === "ready" ? state.passage : null;
    if (!library || !currentPassage) return;
    library.cancelPendingSelection();
    setSearchOpen(false);
    setPassageHeadingFocusRequested(false);
    setTranslationSwitch({ kind: "loading", translationID });
    await readerOperationRef.current!.run(
      async () => {
        try {
          return {
            kind: "ready" as const,
            passage: await library.select(translationID, currentPassage.target),
          };
        } catch (error) {
          return {
            kind: "failed" as const,
            code: error instanceof FixtureLoadError ? error.code : "DELIVERY_FAILED",
          };
        }
      },
      async (result, isCurrent, signal) => {
        if (result.kind === "ready") {
          await persistPassage(result.passage, signal);
          if (!isCurrent() || localDataResetInProgressRef.current) return;
          setState({ kind: "ready", passage: result.passage });
          setTranslationSwitch({ kind: "idle" });
          return;
        }
        setTranslationSwitch({ kind: "failed", translationID, code: result.code });
      },
    );
  };

  const openSearchResult = (target: FixturePassageTarget, translationID?: FixtureTranslationID) => {
    void activateSearchResult(
      target,
      (selected) => navigateTarget(selected, translationID),
      () => setPassageHeadingFocusRequested(true),
    );
  };
  const openProfileReference = async (reference: ProfileReference): Promise<ProfileReferenceOpenResult> => {
    const library = libraryRef.current;
    if (!library || localDataResetInProgressRef.current) return { kind: "interrupted" };
    setSearchOpen(false);
    setPassageHeadingFocusRequested(false);
    setTranslationSwitch({ kind: "idle" });
    const opening = openProfileReferenceSafely(reference, {
      library,
      operations: readerOperationRef.current!,
      isResetting: () => localDataResetInProgressRef.current,
      currentPassage: state.kind === "ready" ? state.passage : undefined,
      persistPassage: async (passage, signal) => {
        const saved = await updateStoredReaderState((current) => stateWithPassage(current, passage), true, signal, false, undefined, { resumeOnly: true });
        if (signal.aborted) return;
        if (!saved) throw new LocalProfileError("The reading position could not be saved. Your current Reader and local profile have not changed.");
        intendedTranslationIDRef.current = passage.translation.identity as FixtureTranslationID;
      },
      commitPassage: (passage) => {
        setState({ kind: "ready", passage });
        window.history.pushState(null, "", passage.route);
        setPassageHeadingFocusRequested(true);
        window.scrollTo(0, 0);
      },
    });
    const cancelIfCurrent = readerOperationRef.current!.capturePendingCancellation();
    const pending = { cancel: () => { if (cancelIfCurrent()) library.cancelPendingSelection(); } };
    pendingProfileReferenceRef.current = pending;
    try { return await opening; }
    finally { if (pendingProfileReferenceRef.current === pending) pendingProfileReferenceRef.current = null; }
  };

  const cancelProfileReference = () => {
    const pending = pendingProfileReferenceRef.current;
    pendingProfileReferenceRef.current = null;
    pending?.cancel();
  };

  const readVerifiedEditionChapter = useCallback((target: { bookID: string; chapter: number }) => {
    const library = libraryRef.current;
    const visibleState = visibleReaderStateRef.current;
    if (!library || visibleState.kind !== "ready") throw new FixtureLoadError("TRANSLATION_UNAVAILABLE");
    return readVisibleReaderEditionChapter(library, visibleState.passage.translation.identity, target);
  }, []);
  const readVerifiedKJVChapter = (target: { bookID: string; chapter: number }) => {
    const library = libraryRef.current;
    if (!library?.verifiedKJVChapter) throw new FixtureLoadError("TRANSLATION_UNAVAILABLE");
    return library.verifiedKJVChapter(target);
  };
  return { state, setState, translationSwitch, setTranslationSwitch, libraryRef,
    intendedTranslationIDRef, readerOperationRef, storage, focus,
    navigate, switchTranslation, openSearchResult, openProfileReference, cancelProfileReference, readVerifiedEditionChapter, readVerifiedKJVChapter };
}
export type ReaderSession = ReturnType<typeof useReaderSession>;
