import type { ReactNode } from "react";

export function SelectedVerseActions({ count, children }: { count: number; children: ReactNode }) {
  return <section className="selected-verse-actions" aria-label="Selected verse actions">
    <h2>{count} {count === 1 ? "verse selected" : "verses selected"}</h2>
    {children}
  </section>;
}
