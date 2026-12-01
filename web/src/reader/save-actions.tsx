import { useState } from "react";
import { Button } from "../components/ui/button.ts";
import { Checkbox } from "../components/ui/checkbox.tsx";
import { Input } from "../components/ui/input.tsx";
import { DEFAULT_PROFILE_FOLDER, type LocalProfileData, type ProfileReference } from "../local-profile.ts";
import { createSaveFolderID, saveMembershipState, type SavedVerseMutation } from "../saved-verses.ts";

export function SaveActions({ references, profile, busy, onBusyChange, onMutation, selectionLabel, embedded = false }: {
  references: readonly ProfileReference[];
  profile: LocalProfileData;
  busy: boolean;
  onBusyChange: (busy: boolean) => void;
  onMutation: (mutation: SavedVerseMutation) => Promise<boolean>;
  selectionLabel?: string;
  embedded?: boolean;
}) {
  const [editorOpen, setEditorOpen] = useState(false);
  const [changes, setChanges] = useState<Record<string, boolean>>({});
  const [newName, setNewName] = useState("");
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const mutate = async (mutation: SavedVerseMutation, success: string): Promise<boolean> => {
    if (busy) return false;
    onBusyChange(true); setMessage(null); setError(null);
    try {
      const saved = await onMutation(mutation);
      if (saved) setMessage(success);
      else setError("The Save change could not be stored. Previous saves and folders remain. Try again when local storage is available.");
      return saved;
    } catch (cause) { setError(cause instanceof Error ? cause.message : "The Save change could not be stored. Previous records remain."); return false; }
    finally { onBusyChange(false); }
  };
  const createFolder = async () => {
    const id = createSaveFolderID();
    if (await mutate({ kind: "create-folder", id, name: newName }, "Folder created on this device. Apply folder choices to save these verses there.")) {
      setNewName(""); setChanges((current) => ({ ...current, [id]: true }));
    }
  };
  const applyChoices = async () => {
    if (await mutate({ kind: "memberships", references, changes: Object.entries(changes).map(([folderID, included]) => ({ folderID, included })) }, "Save folder choices stored on this device.")) setChanges({});
  };
  return <section className={`save-actions${embedded ? " selected-verse-actions-group" : ""}`} aria-label="Save selected verses" aria-busy={busy}>
    {!embedded ? <h2>Save {selectionLabel ?? (references.length === 1 ? "selected verse" : `${references.length} selected verses`)}</h2> : null}
    <div className="save-action-buttons">
      <Button variant="surface" type="button" aria-disabled={busy} onClick={() => { if (!busy) void mutate({ kind: "memberships", references, changes: [{ folderID: DEFAULT_PROFILE_FOLDER.id, included: true }] }, "Saved to Saved verses on this device."); }}>Save selected verses</Button>
      <Button variant="surface" type="button" aria-expanded={editorOpen} aria-disabled={busy} onClick={() => { if (!busy) setEditorOpen((open) => !open); }}>Choose Save folders</Button>
    </div>
    {editorOpen ? <>
      <fieldset className="save-folder-choices" disabled={busy}>
        <legend>Folders for selected verses</legend>
        {profile.folders.map((folder) => {
          const state = saveMembershipState(references, profile, folder.id);
          const changed = Object.hasOwn(changes, folder.id);
          return <label key={folder.id}><Checkbox checked={changed ? changes[folder.id] : state === "all"}
            ref={(node) => { if (node) node.indeterminate = !changed && state === "some"; }}
            onChange={(event) => setChanges((current) => ({ ...current, [folder.id]: event.target.checked }))} />{folder.name}</label>;
        })}
      </fieldset>
      <Button variant="surface" type="button" disabled={!Object.keys(changes).length} aria-disabled={busy} onClick={() => { if (!busy) void applyChoices(); }}>Apply folder choices</Button>
      <form className="save-folder-create" onSubmit={(event) => { event.preventDefault(); if (!busy) void createFolder(); }}>
        <label>New Save folder<Input value={newName} disabled={busy} onChange={(event) => setNewName(event.target.value)} /></label>
        <Button variant="surface" type="submit" disabled={!newName.trim()} aria-disabled={busy}>Create Save folder</Button>
      </form>
    </> : null}
    {busy ? <p role="status">Saving changes…</p> : null}
    {!busy && message ? <p role="status">{message}</p> : null}
    {error ? <p role="alert">{error}</p> : null}
  </section>;
}
