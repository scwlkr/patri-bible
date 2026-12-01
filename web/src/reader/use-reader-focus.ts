import { useEffect, useRef, useState } from "react";
import { fulfillFocusRequest } from "../search-focus.ts";
import type { ReaderState } from "./model.ts";

export function useReaderFocus(state: ReaderState, onSearchRequested?: () => void) {
  const [searchOpen, setSearchOpen] = useState(false);
  const [passageHeadingFocusRequested, setPassageHeadingFocusRequested] = useState(false);
  const searchButtonRef = useRef<HTMLButtonElement>(null);
  const passageHeadingRef = useRef<HTMLHeadingElement>(null);
  const searchRequestRef = useRef(onSearchRequested);
  searchRequestRef.current = onSearchRequested;
  useEffect(() => {
    const handleSearchShortcut = (event: KeyboardEvent) => {
      if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "k") {
        event.preventDefault();
        setSearchOpen(true);
        searchRequestRef.current?.();
      }
    };
    window.addEventListener("keydown", handleSearchShortcut);
    return () => window.removeEventListener("keydown", handleSearchShortcut);
  }, []);

  useEffect(() => {
    if (!passageHeadingFocusRequested || state.kind !== "ready") return;
    if (fulfillFocusRequest(passageHeadingRef.current)) setPassageHeadingFocusRequested(false);
  }, [passageHeadingFocusRequested, state]);

  const closeSearch = () => {
    setSearchOpen(false);
    searchButtonRef.current?.focus();
  };

  return { searchOpen, setSearchOpen, passageHeadingRef, searchButtonRef,
    setPassageHeadingFocusRequested, closeSearch };
}
