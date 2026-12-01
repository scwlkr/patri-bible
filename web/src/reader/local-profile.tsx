import { useEffect, useRef, useState } from "react";
import { Button } from "../components/ui/button.ts";
import { Disclosure } from "../components/ui/disclosure.tsx";
import { decodeLocalProfileFile, defaultLocalProfile, LOCAL_PROFILE_MAXIMUM_BYTES, unavailableProfileEditions, type PortableLocalProfile, type ProfileReference } from "../local-profile.ts";
import { localProfilePresentation, localProfileSummary } from "../local-profile-presentation.ts";
import type { useReaderStorage } from "./use-reader-storage.ts";
import { HighlightGroups } from "./highlight-groups.tsx";
import { SavedFolders } from "./saved-folders.tsx";
import { profileReferenceOpenError, type ProfileReferenceOpenResult } from "../profile-reference-open.ts";
import { ProfileIdentity, ProfileHighlightSummary } from "../components/profile-library.tsx";

function downloadProfile(text: string) {
  const url = URL.createObjectURL(new Blob([text], { type: "application/json" }));
  const link = document.createElement("a");
  link.href = url;
  link.download = "patribible-profile.json";
  document.body.append(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(url), 0);
}
export function LocalProfile({ storage, defaultTranslationID, availableEditionIDs, onOpenReference, inline = false, includeActivity = true, onBusyChange }: {
  storage: ReturnType<typeof useReaderStorage>;
  defaultTranslationID: string;
  availableEditionIDs: readonly string[];
  onOpenReference: (reference: ProfileReference) => Promise<ProfileReferenceOpenResult>;
  inline?: boolean;
  includeActivity?: boolean;
  onBusyChange?: (busy: boolean) => void;
}) {
  const [incoming, setIncoming] = useState<PortableLocalProfile | null>(null);
  const [filename, setFilename] = useState("");
  const [mode, setMode] = useState<"merge" | "replace">("merge");
  const [backupCreated, setBackupCreated] = useState(false);
  const [replaceConfirmed, setReplaceConfirmed] = useState(false);
  const [busy, setBusy] = useState(false);
  useEffect(() => { onBusyChange?.(busy); }, [busy, onBusyChange]);
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [importedResume, setImportedResume] = useState<ProfileReference | null>(null);
  const fileReadVersion = useRef(0);
  const current = localProfilePresentation(storage.storedReaderState, defaultTranslationID, availableEditionIDs);
  const missing = current.unavailableEditionIDs;
  const incomingMissing = incoming ? unavailableProfileEditions(incoming, availableEditionIDs) : [];
  const exportCurrent = async () => {
    setBusy(true); setError(null); setMessage(null);
    try {
      downloadProfile(await storage.exportProfile(defaultTranslationID));
      setBackupCreated(true);
      setMessage("Profile export created. Keep the downloaded file somewhere safe.");
    } catch (cause) { setError(cause instanceof Error ? cause.message : "The profile could not be exported."); }
    finally { setBusy(false); }
  };
  const readImport = async (file: File | undefined) => {
    const version = ++fileReadVersion.current;
    setIncoming(null); setImportedResume(null); setError(null); setMessage(null);
    setMode("merge"); setReplaceConfirmed(false); setFilename(file?.name ?? "");
    if (!file) return;
    setBusy(true);
    try {
      if (file.size > LOCAL_PROFILE_MAXIMUM_BYTES) throw new Error("This profile exceeds the 2 MiB file limit.");
      const parsed = decodeLocalProfileFile(await file.arrayBuffer());
      if (version === fileReadVersion.current) setIncoming(parsed);
    } catch (cause) {
      if (version === fileReadVersion.current) setError(cause instanceof Error ? cause.message : "This profile could not be read. Your local profile has not changed.");
    } finally { if (version === fileReadVersion.current) setBusy(false); }
  };
  const importSelected = async () => {
    if (!incoming || (mode === "replace" && !replaceConfirmed)) return;
    setBusy(true); setError(null); setMessage(null);
    try {
      await storage.importProfile(incoming, mode, defaultTranslationID);
      setMessage(mode === "merge" ? "Profile merged and saved on this device." : "Profile replaced and saved on this device. Your exported backup remains in your downloads.");
      setImportedResume(mode === "replace" ? incoming.reader.resume : null);
      setBackupCreated(false); setReplaceConfirmed(false); setMode("merge");
    } catch (cause) { setError(cause instanceof Error ? cause.message : "The profile could not be saved. Your previous profile has not changed."); }
    finally { setBusy(false); }
  };
  const content = <section className={`${inline ? "" : "reader-panel "}local-profile-panel`} aria-label="Local profile" aria-busy={busy}>
      <h2>Local profile</h2>
      <ProfileIdentity title="This device" detail="Your library stays close. No account required." />
      <p className="profile-counts">{localProfileSummary(current.profile)}</p>
      {includeActivity ? <ProfileHighlightSummary profile={current.profile} /> : null}
      {missing.length ? <p>Kept references need these editions to open: {missing.join(", ")}. They have not been moved to another edition.</p> : null}
      {includeActivity ? <><HighlightGroups highlights={storage.storedReaderState.profile?.highlights ?? []} availableEditionIDs={availableEditionIDs} onOpenReference={onOpenReference} onBusyChange={setBusy} />
      <SavedFolders profile={storage.storedReaderState.profile ?? defaultLocalProfile()} availableEditionIDs={availableEditionIDs}
        busy={busy || storage.profileStorageBlocked} onBusyChange={setBusy} onMutation={(mutation) => storage.updateSavedVerses(mutation, defaultTranslationID)} onOpenReference={onOpenReference} /></> : null}
      <p className="accessibility-note">Browser storage can be evicted or limited in private browsing. Clearing browser data or removing an app can remove local records. Keep exports as backups.</p>
      {storage.profileStorageBlocked ? <p role="alert">Existing local storage could not be read safely. Import and export are unavailable until you explicitly erase local data in Privacy &amp; Support.</p> : null}
      <Button variant="surface" type="button" disabled={busy || storage.profileStorageBlocked} onClick={() => void exportCurrent()}>Export current profile</Button>
      <h2>Import a profile</h2>
      <label className="profile-file-label">Profile JSON file
        <input type="file" accept=".json,application/json" disabled={busy || storage.profileStorageBlocked} onChange={(event) => void readImport(event.target.files?.[0])} />
      </label>
      {incoming ? <>
        <p>{filename}: {localProfileSummary(incoming.profile)}</p>
        {incomingMissing.length ? <p>References for {incomingMissing.join(", ")} will be kept. You need the matching edition to open them.</p> : null}
        <fieldset className="profile-import-options" disabled={busy}>
          <legend>Import behavior</legend>
          <label><input type="radio" name="profile-import-mode" value="merge" checked={mode === "merge"} onChange={() => { setMode("merge"); setReplaceConfirmed(false); }} /> Merge</label>
          <p>Merge keeps your reading position, settings and current highlight colors. If the same Place slot has a different reference, the import stops without changing your profile. Export a backup before choosing Replace.</p>
          <label><input type="radio" name="profile-import-mode" value="replace" checked={mode === "replace"} disabled={!backupCreated} onChange={() => { setMode("replace"); setReplaceConfirmed(false); }} /> Replace</label>
          <p>Replace all reading records, position and settings with this file. Export your current profile first to enable replacement.</p>
          {mode === "replace" ? <label><input type="checkbox" checked={replaceConfirmed} onChange={(event) => setReplaceConfirmed(event.target.checked)} /> I have kept my exported backup and want to replace my local profile.</label> : null}
        </fieldset>
        <Button variant="surface" type="button" disabled={busy || storage.profileStorageBlocked || (mode === "replace" && !replaceConfirmed)} onClick={() => void importSelected()}>{mode === "merge" ? "Merge profile" : "Confirm replacement"}</Button>
      </> : null}
      {message ? <p role="status">{message}</p> : null}
      {error ? <p role="alert">{error}</p> : null}
      {importedResume ? <Button variant="surface" type="button" disabled={busy} onClick={() => {
        setBusy(true); setError(null);
        void onOpenReference(importedResume).then((result) => {
          if (result.kind !== "opened") setError(profileReferenceOpenError(result));
        }).catch(() => setError("The imported reading position could not open. The current Reader and original reference are kept.")).finally(() => setBusy(false));
      }}>Open imported reading position</Button> : null}
    </section>;
  return inline ? content : <Disclosure className="local-profile-disclosure" dismissible={!busy}>
    <summary>
      <svg className="toolbar-bookmark-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.6" aria-hidden="true"><circle cx="12" cy="8" r="3.5" /><path d="M5 21v-2a7 7 0 0 1 14 0v2" /></svg>
      <span className="visually-hidden">Local profile</span>
    </summary>
    {content}
  </Disclosure>;
}
