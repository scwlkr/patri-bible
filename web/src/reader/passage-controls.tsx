import { NativeSelect } from "../components/ui/native-select.tsx";
import { useLayoutEffect, useRef, useState } from "react";
import type { FixturePassage, FixturePassageTarget, FixtureTranslationID, FixtureTranslationOption } from "../fixture-reader.ts";
import { BOOK_SHORT_NAMES } from "../book-abbreviations.ts";
import { TRANSLATION_SHORT_NAMES, FIXTURE_COMPACT_TRANSLATION_NAMES } from "./model.ts";

export function PassageControls({
  passage,
  translations,
  onNavigate,
  onTranslationChange,
  translationDisabled = false,
  translationSwitching,
}: {
  passage: FixturePassage;
  translations: readonly FixtureTranslationOption[];
  onNavigate: (target: FixturePassageTarget) => void;
  onTranslationChange: (translationID: FixtureTranslationID) => void;
  translationDisabled?: boolean;
  translationSwitching: boolean;
}) {
  const [visibleSize, setVisibleSize] = useState<"full" | "short" | "compact">("full");
  const variantRefs = useRef<Record<"full" | "short" | "compact", HTMLElement | null>>({
    full: null,
    short: null,
    compact: null,
  });
  const books = passage.navigation.testaments.flatMap(({ books: testamentBooks }) => testamentBooks);
  const navigateToBook = (bookID: string) => {
    const book = books.find(({ id }) => id === bookID)!;
    onNavigate({ bookID: book.id, chapter: book.chapters[0]!.number });
  };
  useLayoutEffect(() => {
    const toolbar = variantRefs.current.full?.parentElement;
    if (!toolbar?.classList.contains("reader-toolbar")) return;
    const tools = toolbar.querySelector<HTMLElement>(".reader-tools");
    if (!tools) return;

    const chooseVisibleSize = () => {
      const style = getComputedStyle(toolbar);
      const availableWidth = toolbar.clientWidth
        - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight)
        - tools.getBoundingClientRect().width - parseFloat(style.columnGap);
      const size = (["full", "short", "compact"] as const).find((candidate) => (
        (variantRefs.current[candidate]?.getBoundingClientRect().width ?? Infinity) <= availableWidth
      )) ?? "compact";
      setVisibleSize(size);
    };

    let active = true;
    const observer = new ResizeObserver(chooseVisibleSize);
    observer.observe(toolbar);
    observer.observe(tools);
    Object.values(variantRefs.current).forEach((variant) => {
      if (variant) observer.observe(variant);
    });
    chooseVisibleSize();
    void document.fonts.ready.then(() => { if (active) chooseVisibleSize(); });
    return () => {
      active = false;
      observer.disconnect();
    };
  }, [passage.target, passage.translation.identity]);
  return (
    <>
      {(["full", "short", "compact"] as const).map((size) => (
        <nav
          className={`passage-controls passage-controls-${size}${visibleSize === size ? " passage-controls-active" : " passage-controls-measure"}`}
          aria-label="Passage navigation"
          aria-hidden={visibleSize === size ? undefined : true}
          inert={visibleSize === size ? undefined : true}
          ref={(node) => { variantRefs.current[size] = node; }}
          key={size}
        >
          <label className="passage-select passage-book-select">
            <span className="visually-hidden">Book</span>
            <NativeSelect
              value={passage.target.bookID}
              aria-label={size !== "full" ? `Book: ${passage.navigation.currentBook.name}` : undefined}
              title={size !== "full" ? passage.navigation.currentBook.name : undefined}
              onChange={(event) => navigateToBook(event.target.value)}
            >
              {passage.navigation.testaments.map((testament) => (
                <optgroup label={size === "full" ? testament.name : testament.id} key={testament.id}>
                  {testament.books.map((book) => (
                    <option value={book.id} key={book.id} aria-label={size === "full" ? undefined : book.name}>
                      {size === "full" ? book.name : size === "short" ? BOOK_SHORT_NAMES[book.id] : book.id}
                    </option>
                  ))}
                </optgroup>
              ))}
            </NativeSelect>
          </label>
          <label className="passage-select passage-chapter-select">
            <span className="visually-hidden">Chapter</span>
            <NativeSelect
              value={passage.target.chapter}
              onChange={(event) => onNavigate({
                bookID: passage.target.bookID,
                chapter: event.target.value === "whole"
                  ? passage.target.chapter
                  : Number(event.target.value),
              })}
            >
              {passage.target.verse !== undefined ? <option value="whole">{size === "full" ? "Whole chapter" : "All"}</option> : null}
              {passage.navigation.currentBook.chapters.map(({ number }) => (
                <option value={number} key={number}>{number}</option>
              ))}
            </NativeSelect>
          </label>
          <label className="passage-select passage-translation-select">
            <span className="visually-hidden">Translation</span>
            <NativeSelect
              aria-label="Translation"
              value={passage.translation.identity}
              disabled={translationDisabled || translationSwitching}
              onChange={(event) => onTranslationChange(event.target.value as FixtureTranslationID)}
            >
              {translations.map((translation) => (
                <option value={translation.id} key={translation.id}>
                  {size === "full"
                    ? TRANSLATION_SHORT_NAMES[translation.id]
                    : FIXTURE_COMPACT_TRANSLATION_NAMES[translation.id] ?? TRANSLATION_SHORT_NAMES[translation.id]}
                </option>
              ))}
            </NativeSelect>
          </label>
        </nav>
      ))}
    </>
  );
}
