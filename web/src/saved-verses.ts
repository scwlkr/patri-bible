import { DEFAULT_PROFILE_FOLDER, defaultLocalProfile, exportLocalProfile, isProfileReference, LocalProfileError, profileReferenceKey, serializeLocalProfile, type LocalProfileData, type ProfileReference } from "./local-profile.ts";
import type { StoredReaderState } from "./reader-state.ts";

export interface SaveMembershipChange { folderID: string; included: boolean }
export type SavedVerseMutation =
  | { kind: "memberships"; references: readonly ProfileReference[]; changes: readonly SaveMembershipChange[] }
  | { kind: "create-folder"; id: string; name: string }
  | { kind: "rename-folder"; id: string; name: string }
  | { kind: "delete-folder"; id: string };

function validFolderName(name: string, profile: LocalProfileData, exceptID?: string): string {
  const trimmed = name.trim();
  if (!trimmed || Array.from(trimmed).length > 80 || /[\uD800-\uDFFF]/u.test(trimmed)) {
    throw new LocalProfileError("Use a folder name with 1–80 characters.");
  }
  if (profile.folders.some((folder) => folder.id !== exceptID && folder.name.toLowerCase() === trimmed.toLowerCase())) {
    throw new LocalProfileError("A folder with that name already exists. Choose another name.");
  }
  return trimmed;
}

export function stateByUpdatingSavedVerses(state: StoredReaderState, mutation: SavedVerseMutation, defaultTranslationID: string): StoredReaderState {
  const profile = state.profile ?? defaultLocalProfile();
  let nextProfile: LocalProfileData;
  if (mutation.kind === "memberships") {
    if (!mutation.references.length || mutation.references.some((reference) => !isProfileReference(reference) || reference.target.verse === undefined)) {
      throw new LocalProfileError("Choose valid verse or saved-passage references.");
    }
    const folderIDs = new Set(profile.folders.map(({ id }) => id));
    if (new Set(mutation.changes.map(({ folderID }) => folderID)).size !== mutation.changes.length
      || mutation.changes.some(({ folderID, included }) => !folderIDs.has(folderID) || typeof included !== "boolean")) {
      throw new LocalProfileError("A selected folder is unavailable. Choose folders again.");
    }
    const saves = new Map(profile.saves.map((save) => [profileReferenceKey(save.reference), save]));
    for (const reference of mutation.references) {
      const key = profileReferenceKey(reference);
      const memberships = new Set(saves.get(key)?.folderIDs ?? []);
      for (const { folderID, included } of mutation.changes) {
        if (included) memberships.add(folderID);
        else memberships.delete(folderID);
      }
      if (memberships.size) saves.set(key, { reference, folderIDs: [...memberships] });
      else saves.delete(key);
    }
    nextProfile = { ...profile, saves: [...saves.values()] };
  } else if (mutation.kind === "create-folder") {
    if (!/^[a-zA-Z0-9][a-zA-Z0-9_-]{0,79}$/.test(mutation.id) || profile.folders.some(({ id }) => id === mutation.id)) {
      throw new LocalProfileError("That folder identity is unavailable. Try creating the folder again.");
    }
    const name = validFolderName(mutation.name, profile);
    nextProfile = { ...profile, folders: [...profile.folders, { id: mutation.id, name }] };
  } else {
    if (mutation.id === DEFAULT_PROFILE_FOLDER.id) throw new LocalProfileError("Saved verses is the protected default folder. It cannot be renamed or deleted.");
    if (!profile.folders.some(({ id }) => id === mutation.id)) throw new LocalProfileError("This folder is unavailable. Choose another folder.");
    if (mutation.kind === "rename-folder") {
      const name = validFolderName(mutation.name, profile, mutation.id);
      nextProfile = { ...profile, folders: profile.folders.map((folder) => folder.id === mutation.id ? { ...folder, name } : folder) };
    } else {
      nextProfile = {
        ...profile,
        folders: profile.folders.filter(({ id }) => id !== mutation.id),
        saves: profile.saves.map((save) => {
          if (!save.folderIDs.includes(mutation.id)) return save;
          const remaining = save.folderIDs.filter((id) => id !== mutation.id);
          return { ...save, folderIDs: remaining.length ? remaining : [DEFAULT_PROFILE_FOLDER.id] };
        }),
      };
    }
  }
  const next = { ...state, profile: nextProfile };
  serializeLocalProfile(exportLocalProfile(next, defaultTranslationID));
  return next;
}

export function saveMembershipState(references: readonly ProfileReference[], profile: LocalProfileData, folderID: string): "all" | "some" | "none" {
  const saved = new Map(profile.saves.map((save) => [profileReferenceKey(save.reference), save.folderIDs]));
  const count = references.filter((reference) => saved.get(profileReferenceKey(reference))?.includes(folderID)).length;
  return count === 0 ? "none" : count === references.length ? "all" : "some";
}

export function createSaveFolderID(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  return `folder-${Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("")}`;
}
