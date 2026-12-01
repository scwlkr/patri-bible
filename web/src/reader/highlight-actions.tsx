import { Button } from "../components/ui/button.ts";
import { HIGHLIGHT_COLORS, highlightColorName, type HighlightColor } from "../verse-highlights.ts";

export function HighlightActions({ count, activeColor, busy, showProgress = busy, message, error, onColor, onClear, embedded = false }: {
  count: number;
  activeColor: HighlightColor | "mixed" | null;
  busy: boolean;
  showProgress?: boolean;
  message: string | null;
  error: string | null;
  onColor: (color: HighlightColor | null) => void;
  onClear: () => void;
  embedded?: boolean;
}) {
  return <section className={`highlight-actions${embedded ? " selected-verse-actions-group" : ""}`} aria-label="Highlight selected verses" aria-busy={busy}>
    {!embedded ? <h2>Highlight {count === 1 ? "selected verse" : `${count} selected verses`}</h2> : null}
    {activeColor === "mixed" ? <p>Mixed highlights</p> : null}
    <div className="highlight-palette" role="group" aria-label="Highlight colors">
      {HIGHLIGHT_COLORS.map((color) => <Button variant="surface" type="button" key={color}
        className="highlight-color-choice" data-highlight-color={color} aria-label={`Highlight ${highlightColorName(color)}`}
        aria-pressed={activeColor === color} aria-disabled={busy} onClick={() => { if (!busy) onColor(color); }}>
        <span className="highlight-swatch" aria-hidden="true" />{highlightColorName(color)}
        {activeColor === color ? <span aria-hidden="true">✓</span> : null}
      </Button>)}
    </div>
    <div className="highlight-secondary-actions">
      <Button variant="surface" type="button" disabled={activeColor === null} aria-disabled={busy} onClick={() => { if (!busy) onColor(null); }}>Remove highlight</Button>
      <Button variant="surface" type="button" aria-disabled={busy} onClick={() => { if (!busy) onClear(); }}>Clear verse selection</Button>
    </div>
    {showProgress ? <p role="status">Saving highlight change…</p> : null}
    {!busy && message ? <p role="status">{message}</p> : null}
    {error ? <p role="alert">{error}</p> : null}
  </section>;
}
