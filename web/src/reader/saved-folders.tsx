import { useRef, useState } from "react";
import { Button } from "../components/ui/button.ts";
import { Input } from "../components/ui/input.tsx";
import { NativeSelect } from "../components/ui/native-select.tsx";
import { DEFAULT_PROFILE_FOLDER, type LocalProfileData, type ProfileReference } from "../local-profile.ts";
import { createSaveFolderID, type SavedVerseMutation } from "../saved-verses.ts";
import { profileReferenceLabel } from "../verse-highlights.ts";
import { profileReferenceOpenError, type ProfileReferenceOpenResult } from "../profile-reference-open.ts";

export function SavedFolders({ profile, availableEditionIDs, busy, onBusyChange, onMutation, onOpenReference }: {
  profile: LocalProfileData;
  availableEditionIDs: readonly string[];
  busy: boolean;
  onBusyChange: (busy: boolean) => void;
  onMutation: (mutation: SavedVerseMutation) => Promise<boolean>;
  onOpenReference: (reference: ProfileReference) => Promise<ProfileReferenceOpenResult>;
}) {
  const [selectedID, setSelectedID] = useState<string>(DEFAULT_PROFILE_FOLDER.id);
  const [newName, setNewName] = useState("");
  const [renameName, setRenameName] = useState("");
  const [renaming, setRenaming] = useState(false);
  const [confirmingDelete, setConfirmingDelete] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [operation, setOperation] = useState<"saving" | "opening" | null>(null);
  const pickerRef = useRef<HTMLSelectElement>(null);
  const folder = profile.folders.find(({ id }) => id === selectedID) ?? profile.folders[0]!;
  const saved = profile.saves.filter(({ folderIDs }) => folderIDs.includes(folder.id));
  const available = new Set(availableEditionIDs);
  const mutate = async (mutation: SavedVerseMutation, success: string): Promise<boolean> => {
    if (busy) return false;
    onBusyChange(true); setOperation("saving"); setMessage(null); setError(null);
    try {
      const persisted = await onMutation(mutation);
      if (persisted) setMessage(success);
      else setError("The folder change could not be saved. Previous records remain. Try again when local storage is available.");
      return persisted;
    } catch (cause) { setError(cause instanceof Error ? cause.message : "The folder change could not be saved. Previous records remain."); return false; }
    finally { setOperation(null); onBusyChange(false); }
  };
  const createFolder = async () => {
    const id = createSaveFolderID();
    if (await mutate({ kind: "create-folder", id, name: newName }, "Save folder created on this device.")) {
      setNewName(""); setSelectedID(id); setRenaming(false); setConfirmingDelete(false);
    }
  };
  const deleteFolder = async () => {
    if (await mutate({ kind: "delete-folder", id: folder.id }, "Folder deleted. Passages saved only there moved to Saved verses; other memberships remain.")) {
      setSelectedID(DEFAULT_PROFILE_FOLDER.id); setConfirmingDelete(false); setRenaming(false); pickerRef.current?.focus();
    }
  };
  const openSavedPassage = async (reference: ProfileReference, disclosure: HTMLDetailsElement | null) => {
    if (busy) return;
    onBusyChange(true); setOperation("opening"); setMessage(null); setError(null);
    try {
      const result = await onOpenReference(reference);
      if (result.kind === "opened") { if (disclosure) disclosure.open = false; }
      else setError(profileReferenceOpenError(result));
    } catch { setError("This saved passage could not open. The current Reader and original reference are kept."); }
    finally { setOperation(null); onBusyChange(false); }
  };
  return <section className="saved-folders" aria-label="Saved folders" aria-busy={busy}>
    <h2>Saved folders</h2>
    <label>Browse Save folder<NativeSelect ref={pickerRef} value={folder.id} disabled={busy} onChange={(event) => {
      setSelectedID(event.target.value); setRenaming(false); setConfirmingDelete(false); setMessage(null); setError(null);
    }}>{profile.folders.map(({ id, name }) => <option key={id} value={id}>{name}</option>)}</NativeSelect></label>
    <h3>{folder.name} ({saved.length})</h3>
    {saved.length ? <ul className="saved-passage-list">{saved.map(({ reference }) => {
      const label = profileReferenceLabel(reference);
      return <li key={label}>
        <Button variant="surface" type="button" disabled={busy || !available.has(reference.translationID)} onClick={(event) => {
          const disclosure = event.currentTarget.closest("details");
          void openSavedPassage(reference, disclosure);
        }}>Open saved {label}</Button>
        {!available.has(reference.translationID) ? <p>Needs {reference.translationID} to open. This edition is unavailable here; the original reference is kept.</p> : null}
        <Button variant="plain" type="button" aria-label={`Remove ${label} from ${folder.name}`} aria-disabled={busy} onClick={() => {
          if (!busy) void mutate({ kind: "memberships", references: [reference], changes: [{ folderID: folder.id, included: false }] }, `Passage removed from ${folder.name}. Other memberships, Highlight and Bookmark remain.`);
        }}>Remove from this folder</Button>
      </li>;
    })}</ul> : <p>No saved passages.</p>}
    {folder.id !== DEFAULT_PROFILE_FOLDER.id ? <>
      <div className="save-action-buttons">
        <Button variant="surface" type="button" aria-disabled={busy} onClick={() => { if (!busy) { setRenameName(folder.name); setRenaming(true); setConfirmingDelete(false); } }}>Rename Save folder</Button>
        <Button variant="surface" type="button" aria-disabled={busy} onClick={() => { if (!busy) { setConfirmingDelete(true); setRenaming(false); } }}>Delete Save folder</Button>
      </div>
      {renaming ? <form className="save-folder-create" onSubmit={(event) => {
        event.preventDefault();
        if (!busy) void mutate({ kind: "rename-folder", id: folder.id, name: renameName }, "Save folder renamed on this device.").then((persisted) => { if (persisted) setRenaming(false); });
      }}><label>Rename folder name<Input value={renameName} disabled={busy} onChange={(event) => setRenameName(event.target.value)} /></label>
        <Button variant="surface" type="submit" disabled={!renameName.trim()} aria-disabled={busy}>Confirm folder name</Button>
        <Button variant="plain" type="button" disabled={busy} onClick={() => setRenaming(false)}>Cancel rename</Button>
      </form> : null}
      {confirmingDelete ? <div className="save-folder-delete" role="group" aria-label={`Delete ${folder.name}?`}>
        <p>Delete {folder.name}? Passages saved only in this folder move to Saved verses. For passages in other folders, only this membership is removed. Highlight and Bookmark stay intact.</p>
        <Button variant="surface" type="button" aria-disabled={busy} onClick={() => { if (!busy) void deleteFolder(); }}>Confirm delete folder</Button>
        <Button variant="plain" type="button" disabled={busy} onClick={() => setConfirmingDelete(false)}>Cancel folder deletion</Button>
      </div> : null}
    </> : null}
    <form className="save-folder-create" onSubmit={(event) => { event.preventDefault(); if (!busy) void createFolder(); }}>
      <label>New folder name<Input value={newName} disabled={busy} onChange={(event) => setNewName(event.target.value)} /></label>
      <Button variant="surface" type="submit" disabled={!newName.trim()} aria-disabled={busy}>Create folder</Button>
    </form>
    {operation ? <p role="status">{operation === "saving" ? "Saving folder change…" : "Verifying saved passage…"}</p> : null}
    {!busy && message ? <p role="status">{message}</p> : null}
    {error ? <p role="alert">{error}</p> : null}
  </section>;
}
