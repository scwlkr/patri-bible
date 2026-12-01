import { useRef, useState, type RefObject } from "react";
import type { FixturePassage } from "../fixture-reader.ts";
import { scriptureBlocksForDisplay } from "../scripture-presentation.ts";
import { Button } from "../components/ui/button.ts";
import { profileReferenceKey, type ProfileHighlight, type ProfileReference, type LocalProfileData } from "../local-profile.ts";
import { highlightColorName, highlightReferencesForSelection, selectionHighlightColor, type HighlightColor } from "../verse-highlights.ts";
import { HighlightActions } from "./highlight-actions.tsx";
import { SaveActions } from "./save-actions.tsx";
import { SelectedVerseActions } from "./selected-verse-actions.tsx";
import type { SavedVerseMutation } from "../saved-verses.ts";

export function PassageDisplay({ passage, passageHeadingRef, highlights, onHighlightChange, profile, onSaveChange }: {
  passage: FixturePassage;
  passageHeadingRef: RefObject<HTMLHeadingElement | null>;
  highlights: readonly ProfileHighlight[];
  onHighlightChange: (references: readonly ProfileReference[], color: HighlightColor | null) => Promise<boolean>;
  profile: LocalProfileData;
  onSaveChange: (mutation: SavedVerseMutation) => Promise<boolean>;
}) {
  const [selected, setSelected] = useState<number[]>([]);
  const [busy, setBusy] = useState(false);
  const [savingHighlight, setSavingHighlight] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const anchor = useRef<number | null>(null);
  const verseButtons = useRef(new Map<number, HTMLButtonElement>());
  const highlightMap = new Map(highlights.map(({ reference, color }) => [profileReferenceKey(reference), color]));
  const references = selected.length ? highlightReferencesForSelection(passage, selected) : [];
  const activeColor = selectionHighlightColor(references, highlights);
  const selectVerse = (number: number, range: boolean) => {
    setMessage(null); setError(null);
    if (range && anchor.current !== null) {
      const first = Math.min(anchor.current, number), last = Math.max(anchor.current, number);
      const rangeNumbers = passage.verses.filter(({ number: value }) => value >= first && value <= last).map(({ number: value }) => value);
      setSelected((current) => [...new Set([...current, ...rangeNumbers])].sort((a, b) => a - b));
    } else {
      anchor.current = number;
      setSelected((current) => current.includes(number) ? current.filter((value) => value !== number) : [...current, number].sort((a, b) => a - b));
    }
  };
  const changeHighlight = async (color: HighlightColor | null) => {
    if (busy || !references.length) return;
    setBusy(true); setSavingHighlight(true); setMessage(null); setError(null);
    try {
      const saved = await onHighlightChange(references, color);
      if (saved) setMessage(`${color ? `${highlightColorName(color)} highlight saved` : "Highlight removed"} for ${references.length} ${references.length === 1 ? "verse" : "verses"} on this device.`);
      else setError("The highlight change could not be saved. Previous highlights remain. Try again when local storage is available.");
    } catch (cause) { setError(cause instanceof Error ? cause.message : "The highlight change could not be saved. Previous highlights remain."); }
    finally { setBusy(false); setSavingHighlight(false); }
  };
  const clearSelection = () => {
    const returnFocus = verseButtons.current.get(anchor.current ?? selected[0]!);
    setSelected([]); setMessage(null); setError(null); anchor.current = null;
    returnFocus?.focus();
  };
  return (
    <article className="scripture-article" aria-labelledby="passage-reference">
      <div className="passage-title">
        <h1 ref={passageHeadingRef} id="passage-reference" tabIndex={-1} aria-label={passage.accessibleLocation}>
          {passage.reference}
        </h1>
        <p className="translation-kicker">{passage.translation.name}</p>
        <span className="passage-divider" aria-hidden="true"><span className="divider-mark" /></span>
      </div>
      {selected.length ? <SelectedVerseActions count={selected.length}>
        <HighlightActions embedded count={selected.length} activeColor={activeColor} busy={busy} showProgress={savingHighlight} message={message} error={error}
          onColor={(color) => void changeHighlight(color)} onClear={clearSelection} />
        <SaveActions embedded key={references.map(profileReferenceKey).join("|")} references={references} profile={profile} busy={busy} onBusyChange={setBusy} onMutation={onSaveChange} />
      </SelectedVerseActions> : null}
      <p className="location-status visually-hidden" role="status" aria-live="polite">
        {passage.accessibleLocation} · {passage.translation.name}
      </p>
      {passage.verses.map((verse) => {
        const blocks = scriptureBlocksForDisplay(verse);
        const reference = { translationID: passage.translation.identity, target: { bookID: passage.target.bookID, chapter: passage.target.chapter, verse: verse.number } };
        const color = highlightMap.get(profileReferenceKey(reference));
        const isSaved = profile.saves.some((save) => profileReferenceKey(save.reference) === profileReferenceKey(reference));
        const isSelected = selected.includes(verse.number);
        return (
          <div className="verse-block" key={verse.number} data-verse-number={verse.number} data-highlight-color={color} data-verse-selected={isSelected ? "true" : undefined} data-verse-saved={isSaved ? "true" : undefined}>
            {verse.presentation?.headings.map((heading, index) => (
              <h2 className={`scripture-heading heading-${heading.kind} heading-level-${heading.level}`} key={`${verse.number}-heading-${index}`}>
                {heading.text}
              </h2>
            ))}
            {blocks.map((block, index) => (
              <p className={[
                "verse", `verse-${block.style}`,
                block.level === null ? "" : `${block.style}-level-${block.level}`,
                block.paragraphStart ? "paragraph-start" : "",
              ].filter(Boolean).join(" ")} key={`${verse.number}-block-${index}`}>
                {index === 0 ? <sup><Button variant="plain" type="button" className="verse-selection-button" disabled={busy}
                  ref={(node) => { if (node) verseButtons.current.set(verse.number, node); else verseButtons.current.delete(verse.number); }}
                  aria-label={`Select verse ${verse.number}${color ? `. ${highlightColorName(color)} highlight` : ""}${isSaved ? ". Saved" : ""}`} aria-pressed={isSelected}
                  onClick={(event) => selectVerse(verse.number, event.shiftKey)}>{verse.number}</Button></sup> : null}
                {block.text}
              </p>
            ))}
            {isSaved ? <span className="verse-save-marker" aria-label={`Verse ${verse.number} saved`}>✓</span> : null}
            {verse.presentation?.footnotes.length ? (
              <ol className="verse-footnotes" aria-label={`Footnotes for verse ${verse.number}`}>
                {verse.presentation?.footnotes.map((footnote, index) => (
                  <li key={`${verse.number}-footnote-${index}`}>
                    <sup aria-hidden="true">{footnote.caller}</sup>
                    <span className="footnote-reference">{footnote.reference}</span> {footnote.text}
                  </li>
                ))}
              </ol>
            ) : null}
          </div>
        );
      })}
    </article>
  );
}
