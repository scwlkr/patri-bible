import { useEffect, useRef } from "react";
import type { FixturePassage, FixturePassageTarget } from "../fixture-reader.ts";
import { Button } from "../components/ui/button.ts";

export function ChapterGutterControls({
  passage,
  onNavigate,
  searchOpen,
}: {
  passage: FixturePassage;
  onNavigate: (target: FixturePassageTarget) => void;
  searchOpen: boolean;
}) {
  const controlsRef = useRef<HTMLElement>(null);

  useEffect(() => {
    const controls = controlsRef.current;
    const readerMain = controls?.parentElement;
    const article = readerMain?.querySelector(".scripture-article");
    if (!controls || !readerMain || !article) return;

    const updateVisibility = () => {
      const { top, bottom } = article.getBoundingClientRect();
      const midpoint = window.innerHeight / 2;
      const panelAtControls = Array.from(readerMain.querySelectorAll(
        ".reader-tools details[open] .reader-panel, .search-panel",
      )).some((panel) => {
        const bounds = panel.getBoundingClientRect();
        return bounds.top < midpoint + 22 && bounds.bottom > midpoint - 22;
      });
      controls.style.visibility = panelAtControls
        || (window.scrollY > 0 && (top > midpoint + 22 || bottom < midpoint - 22))
        ? "hidden"
        : "";
    };
    const alignWithReader = () => {
      const { left, width } = readerMain.getBoundingClientRect();
      controls.style.left = `${left}px`;
      controls.style.width = `${width}px`;
      updateVisibility();
    };
    const observer = new ResizeObserver(alignWithReader);
    observer.observe(readerMain);
    observer.observe(article);
    const details = readerMain.querySelectorAll(".reader-tools details");
    details.forEach((detail) => detail.addEventListener("toggle", updateVisibility));
    window.addEventListener("resize", alignWithReader);
    window.addEventListener("scroll", updateVisibility, { passive: true });
    alignWithReader();
    return () => {
      observer.disconnect();
      details.forEach((detail) => detail.removeEventListener("toggle", updateVisibility));
      window.removeEventListener("resize", alignWithReader);
      window.removeEventListener("scroll", updateVisibility);
    };
  }, [searchOpen]);

  return (
    <nav className="chapter-gutter-controls" aria-label="Chapter navigation" ref={controlsRef}>
      <Button variant="navigation" size="icon"
        type="button"
        aria-label="Previous chapter"
        disabled={!passage.navigation.previousChapter}
        onClick={() => passage.navigation.previousChapter && onNavigate(passage.navigation.previousChapter)}
      >
        <span aria-hidden="true">‹</span>
      </Button>
      <Button variant="navigation" size="icon"
        type="button"
        aria-label="Next chapter"
        disabled={!passage.navigation.nextChapter}
        onClick={() => passage.navigation.nextChapter && onNavigate(passage.navigation.nextChapter)}
      >
        <span aria-hidden="true">›</span>
      </Button>
    </nav>
  );
}
