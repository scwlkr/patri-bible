import type { RefObject } from "react";
import { Button } from "../components/ui/button.ts";
import { SiteHeader } from "../components/site/shell.ts";
import { AppStoreHint } from "../app-store-hint.tsx";

export function ReaderSiteHeader({ onSearch, onMenu, searchButtonRef, menuButtonRef, onYou, onRead, youOpen = false, youButtonRef }: {
  onSearch: () => void;
  onMenu: () => void;
  searchButtonRef: RefObject<HTMLButtonElement | null>;
  menuButtonRef: RefObject<HTMLButtonElement | null>;
  onYou: () => void;
  onRead?: () => void;
  youOpen?: boolean;
  youButtonRef: RefObject<HTMLButtonElement | null>;
}) {
  return <SiteHeader active={youOpen ? "you" : "read"}
    onRead={() => onRead ? onRead() : document.getElementById("passage-reference")?.scrollIntoView({ block: "start" })}
    leadingAction={<Button variant="plain" ref={menuButtonRef} className="mobile-menu-button" type="button" aria-label="Open book list" onClick={onMenu}>☰</Button>}
    appHint={<AppStoreHint />}
    readerNavigation={<Button ref={youButtonRef} variant="plain" type="button" aria-current={youOpen ? "page" : undefined} onClick={onYou}>You</Button>}
    trailingAction={<Button variant="plain" ref={searchButtonRef} className="header-search" type="button" aria-label="Exact search" onClick={onSearch}>
      <span className="search-glyph" aria-hidden="true" /><span>Exact search</span><kbd>⌘ K</kbd>
    </Button>}
  />;
}
