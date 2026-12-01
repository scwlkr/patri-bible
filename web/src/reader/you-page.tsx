import { useEffect, useRef, useState } from "react";
import { Button } from "../components/ui/button.ts";
import { defaultLocalProfile, type ProfileReference } from "../local-profile.ts";
import type { ProfileReferenceOpenResult } from "../profile-reference-open.ts";
import type { useReaderStorage } from "./use-reader-storage.ts";
import { HighlightGroups } from "./highlight-groups.tsx";
import { SavedFolders } from "./saved-folders.tsx";
import { PresentationSettings } from "./preferences.tsx";
import { LocalProfile } from "./local-profile.tsx";
import { ProfileHighlightSummary, ProfileLibraryTotals } from "../components/profile-library.tsx";

export function YouPage({ storage, defaultTranslationID, availableEditionIDs, current, isOnline, onOpenReference, onClose, isCurrentPresentation }: {
  storage: ReturnType<typeof useReaderStorage>;
  defaultTranslationID: string;
  availableEditionIDs: readonly string[];
  current: ProfileReference | null;
  isOnline: boolean;
  onOpenReference: (reference: ProfileReference) => Promise<ProfileReferenceOpenResult>;
  onClose: (returnToTrigger: boolean) => void;
  isCurrentPresentation: () => boolean;
}) {
  const headingRef = useRef<HTMLHeadingElement>(null);
  const [busy, setBusy] = useState(false);
  useEffect(() => { headingRef.current?.focus(); }, []);
  const profile = storage.storedReaderState.profile ?? defaultLocalProfile();
  const openActivity = async (reference: ProfileReference) => {
    if (busy || !isCurrentPresentation()) return { kind: "interrupted" } as const;
    setBusy(true);
    try {
      const result = await onOpenReference(reference);
      if (!isCurrentPresentation()) return { kind: "interrupted" } as const;
      if (result.kind === "opened") onClose(false);
      return result;
    } finally { if (isCurrentPresentation()) setBusy(false); }
  };
  return <article id="you-page" className="you-page" aria-labelledby="you-heading" onKeyDown={(event) => {
    if (event.key === "Escape" && !event.defaultPrevented && !busy) {
      event.preventDefault(); onClose(true);
    }
  }}>
    <div className="you-page-heading">
      <div><h1 id="you-heading" ref={headingRef} tabIndex={-1}>Your Library</h1>
        <p className="profile-page-subtitle">Your Bible. Your place.</p></div>
      <Button variant="surface" type="button" disabled={busy} onClick={() => onClose(false)}>Back to Reader</Button>
    </div>
    <p className="you-local-status">Local profile · {isOnline ? "On this device" : "Offline"}</p>
    <section className="you-activity" aria-labelledby="you-activity-heading">
      <h2 id="you-activity-heading">Activity</h2>
      <ProfileHighlightSummary profile={profile} />
      <ProfileLibraryTotals profile={profile} />
      <fieldset className="you-activity-controls" disabled={busy}>
      <legend className="visually-hidden">Activity controls</legend>
      <HighlightGroups highlights={profile.highlights} availableEditionIDs={availableEditionIDs}
        onOpenReference={openActivity} onBusyChange={setBusy} />
      <SavedFolders profile={profile} availableEditionIDs={availableEditionIDs}
        busy={busy || storage.profileStorageBlocked} onBusyChange={setBusy}
        onMutation={(mutation) => storage.updateSavedVerses(mutation, defaultTranslationID)} onOpenReference={openActivity} />
      </fieldset>
    </section>
    <section className="you-settings" aria-labelledby="you-settings-heading">
      <h2 id="you-settings-heading">Settings</h2>
      <PresentationSettings disabled={busy} presentation={storage.storedReaderState.presentation} onPresentationChange={storage.updatePresentation} />
      {storage.readerStateCode ? <p className="reader-state-status" role="alert">
        Local reading records or settings could not be saved on this device. Display changes may not survive restart. <code>{storage.readerStateCode}</code>
        {storage.readerStateCode === "LOCAL_PROFILE_LIMIT" ? " This change would exceed the supported portable profile limits and was not saved."
            : " Try again when local storage is available."}
      </p> : null}
      <LocalProfile inline includeActivity={false} onBusyChange={setBusy} storage={storage} defaultTranslationID={defaultTranslationID}
        availableEditionIDs={availableEditionIDs} onOpenReference={openActivity} />
      <p><a href="https://patribible.com/privacy">Privacy</a> · <a href="https://patribible.com/support">Support</a></p>
    </section>
  </article>;
}
