import type { StoredReaderState } from "./reader-state.ts";
import type { ProfileReference } from "./local-profile.ts";
import { defaultLocalProfile, exportLocalProfile, isProfileReference, LocalProfileError, profileReferenceKey, serializeLocalProfile } from "./local-profile.ts";

export const READING_PLACE_SLOTS = [
  { slot: 1, color: "blue", name: "Blue" },
  { slot: 2, color: "purple", name: "Purple" },
  { slot: 3, color: "green", name: "Green" },
] as const;

export function stateBySettingReadingPlace(state: StoredReaderState, slot: number, reference: ProfileReference,
  defaultTranslationID: string, replacing: ProfileReference | null = null): StoredReaderState {
  if (![1, 2, 3].includes(slot) || !isProfileReference(reference)) throw new LocalProfileError("Choose a valid reading place and slot from 1 to 3.");
  const profile = exportLocalProfile(state, defaultTranslationID).profile;
  const current = profile.readingPlaces.find((place) => place.slot === slot);
  if ((current ? profileReferenceKey(current.reference) : null) !== (replacing ? profileReferenceKey(replacing) : null)) {
    throw new LocalProfileError("This slot changed. Choose the place to replace again. Nothing was changed.");
  }
  const next = { ...state, profile: { ...profile, readingPlaces: [
    ...profile.readingPlaces.filter((place) => place.slot !== slot),
    { slot, reference: { ...reference, target: { ...reference.target } } },
  ].sort((a, b) => a.slot - b.slot) } };
  serializeLocalProfile(exportLocalProfile(next, defaultTranslationID));
  return next;
}

export function stateByRemovingReadingPlace(state: StoredReaderState, slot: number, reference: ProfileReference,
  defaultTranslationID: string): StoredReaderState {
  const profile = exportLocalProfile(state, defaultTranslationID).profile;
  const current = profile.readingPlaces.find((place) => place.slot === slot);
  if (!current || profileReferenceKey(current.reference) !== profileReferenceKey(reference)) {
    throw new LocalProfileError("This slot changed. Choose the place to remove again. Nothing was changed.");
  }
  const next = { ...state, profile: { ...profile, readingPlaces: profile.readingPlaces.filter((place) => place.slot !== slot) } };
  serializeLocalProfile(exportLocalProfile(next, defaultTranslationID));
  return next;
}
