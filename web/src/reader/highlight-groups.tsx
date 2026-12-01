import { useState } from "react";
import { Button } from "../components/ui/button.ts";
import type { ProfileHighlight, ProfileReference } from "../local-profile.ts";
import { highlightedPassagesByColor, highlightColorName, profileReferenceLabel } from "../verse-highlights.ts";
import { profileReferenceOpenError, type ProfileReferenceOpenResult } from "../profile-reference-open.ts";

export function HighlightGroups({ highlights, availableEditionIDs, onOpenReference, onBusyChange }: {
  highlights: readonly ProfileHighlight[];
  availableEditionIDs: readonly string[];
  onOpenReference: (reference: ProfileReference) => Promise<ProfileReferenceOpenResult>;
  onBusyChange: (busy: boolean) => void;
}) {
  const [opening, setOpening] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const open = async (reference: ProfileReference, disclosure: HTMLDetailsElement | null) => {
    if (opening) return;
    setOpening(true); setError(null); onBusyChange(true);
    try {
      const result = await onOpenReference(reference);
      if (result.kind === "opened") { if (disclosure) disclosure.open = false; }
      else setError(profileReferenceOpenError(result));
    } catch (cause) { setError(`${cause instanceof Error ? cause.message : "This saved passage could not open."} Your current Reader and original reference are kept.`); }
    finally { setOpening(false); onBusyChange(false); }
  };
  const available = new Set(availableEditionIDs);
  return <section className="profile-highlight-groups" aria-label="Highlights by color">
    <h2>Highlights by color</h2>
    {highlights.length ? highlightedPassagesByColor(highlights).filter(({ references }) => references.length).map(({ color, references }) =>
      <div className="profile-highlight-color-group" key={color} data-highlight-color={color}>
        <h3><span className="highlight-swatch" aria-hidden="true" />{highlightColorName(color)} ({references.length})</h3>
        <ul>{references.map((reference) => {
          const label = profileReferenceLabel(reference);
          const canOpen = available.has(reference.translationID);
          return <li key={label}>
            <Button variant="surface" type="button" disabled={!canOpen} aria-disabled={opening} onClick={(event) => {
              const disclosure = event.currentTarget.closest("details");
              void open(reference, disclosure);
            }}>Open {label}</Button>
            {!canOpen ? <p>Needs {reference.translationID} to open. This edition is unavailable here; the original reference is kept.</p> : null}
          </li>;
        })}</ul>
      </div>) : <p>No highlights yet.</p>}
    {opening ? <p role="status">Verifying saved passage…</p> : null}
    {error ? <p role="alert">{error}</p> : null}
  </section>;
}
