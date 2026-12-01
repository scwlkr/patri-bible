import { Button } from "../components/ui/button.ts";
import { useEffect, useRef, useState, type RefObject } from "react";
import type { FixturePassage, FixturePassageTarget } from "../fixture-reader.ts";

export function ReaderSidebar({
  passage,
  onNavigate,
  onClose,
  open,
  triggerRef,
}: {
  passage: FixturePassage;
  onNavigate: (target: FixturePassageTarget) => void;
  onClose: () => void;
  open: boolean;
  triggerRef: RefObject<HTMLButtonElement | null>;
}) {
  const sidebarRef = useRef<HTMLElement>(null);
  useEffect(() => {
    if (!open || !window.matchMedia("(max-width: 760px)").matches) return;
    const sidebar = sidebarRef.current;
    // Wait until native trigger activation completes before moving sheet focus.
    const focusFrame = requestAnimationFrame(() => sidebar?.querySelector<HTMLButtonElement>(".sidebar-close")?.focus());
    const dismissOutside = (event: PointerEvent) => {
      if (event.target instanceof Node && !sidebar?.contains(event.target) && !triggerRef.current?.contains(event.target)) {
        onClose();
      }
    };
    document.addEventListener("pointerdown", dismissOutside);
    return () => { cancelAnimationFrame(focusFrame); document.removeEventListener("pointerdown", dismissOutside); };
  }, [open, onClose, triggerRef]);
  const closeAndReturnFocus = () => { onClose(); triggerRef.current?.focus(); };
  const currentTestament = passage.navigation.testaments.find(({ books }) =>
    books.some(({ id }) => id === passage.target.bookID),
  )?.id ?? "old";
  const [expanded, setExpanded] = useState<"old" | "new" | null>(currentTestament);
  useEffect(() => setExpanded(currentTestament), [currentTestament]);
  return (
    <aside ref={sidebarRef} className="reader-sidebar" aria-label="Books of the Bible" onKeyDown={(event) => {
      if (open && event.key === "Escape") { event.preventDefault(); closeAndReturnFocus(); }
    }} onBlur={(event) => {
      if (open && event.relatedTarget instanceof Node && !event.currentTarget.contains(event.relatedTarget)) onClose();
    }}>
      <div className="sidebar-heading-row">
        <p className="sidebar-eyebrow">Holy Bible</p>
        <Button variant="plain" className="sidebar-close" type="button" onClick={closeAndReturnFocus} aria-label="Close book list">×</Button>
      </div>
      <nav aria-label="Books of the Bible">
        {passage.navigation.testaments.map((testament) => (
          <div className="testament-group" key={testament.id}>
            <Button variant="plain"
              type="button"
              className="testament-toggle"
              aria-expanded={expanded === testament.id}
              onClick={() => setExpanded(expanded === testament.id ? null : testament.id)}
            >
              <span className="small-book-mark" aria-hidden="true">▥</span>
              <span>{testament.name}</span>
              <span className="testament-chevron" aria-hidden="true">⌄</span>
            </Button>
            {expanded === testament.id ? (
              <ul className="book-list">
                {testament.books.map((book) => (
                  <li key={book.id}>
                    <Button variant="plain"
                      type="button"
                      className={book.id === passage.target.bookID ? "selected-book" : ""}
                      aria-current={book.id === passage.target.bookID ? "location" : undefined}
                      onClick={() => {
                        onNavigate({ bookID: book.id, chapter: 1 });
                        onClose();
                      }}
                    >
                      {book.name}
                    </Button>
                  </li>
                ))}
              </ul>
            ) : null}
          </div>
        ))}
      </nav>
    </aside>
  );
}
