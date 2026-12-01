import type { StoredReaderState } from "./reader-state.ts";
import { defaultLocalProfile, type LocalProfileData } from "./local-profile.ts";

export function localProfileSummary(profile: LocalProfileData): string {
  const { highlights, saves, folders, readingPlaces } = profile;
  const count = (value: number, label: string) => `${value} ${label}${value === 1 ? "" : "s"}`;
  return [count(highlights.length, "highlight"), count(saves.length, "save"), count(folders.length, "folder"),
    count(readingPlaces.length, "reading place")].join(" · ");
}

// Read-only projection of validated stored data. This is not a portable document; exports and writes still validate
// their complete shape, record limits and canonical bytes through local-profile.ts.
export function localProfilePresentation(state: StoredReaderState, defaultTranslationID: string,
  availableEditionIDs: readonly string[]): { profile: LocalProfileData; unavailableEditionIDs: string[] } {
  const profile = state.profile ?? defaultLocalProfile();
  const references = [...profile.highlights, ...profile.saves, ...profile.readingPlaces]
    .map(({ reference }) => reference);
  if (state.resume) references.push(state.resume);
  const available = new Set(availableEditionIDs);
  return { profile, unavailableEditionIDs: [...new Set(references.map(({ translationID }) => translationID)
    .filter((id) => !available.has(id)))].sort() };
}
