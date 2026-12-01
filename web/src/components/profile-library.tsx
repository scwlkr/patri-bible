import type { LocalProfileData } from "../local-profile.ts";
import { HIGHLIGHT_COLORS, highlightColorName } from "../verse-highlights.ts";

export function ProfileIdentity({ title, detail }: { title: string; detail: string }) {
  return <div className="profile-identity">
    <span className="profile-identity-symbol" aria-hidden="true">
      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.4">
        <circle cx="12" cy="8" r="3.5" /><path d="M5 21v-2a7 7 0 0 1 14 0v2" />
      </svg>
    </span>
    <div><strong>{title}</strong><p>{detail}</p></div>
  </div>;
}

export function ProfileHighlightSummary({ profile }: { profile: LocalProfileData }) {
  return <dl className="profile-highlight-summary" aria-label="Highlight counts">
    {HIGHLIGHT_COLORS.map(color => <div key={color} data-highlight-color={color}>
      <dt><span className="profile-count-swatch" aria-hidden="true" />{highlightColorName(color)}</dt>
      <dd>{profile.highlights.filter(record => record.color === color).length}</dd>
    </div>)}
  </dl>;
}

export function ProfileLibraryTotals({ profile }: { profile: LocalProfileData }) {
  return <dl className="profile-library-totals" aria-label="Library totals">
    <div><dt>Saved passages</dt><dd>{profile.saves.length}</dd></div>
    <div><dt>Folders</dt><dd>{profile.folders.length}</dd></div>
    <div><dt>Reading places</dt><dd>{profile.readingPlaces.length}</dd></div>
  </dl>;
}
