import { useCallback, useEffect, useRef, useState } from "react";
import { SkipLink } from "../components/site/shell.ts";
import { FixtureLoadError } from "../fixture-reader.ts";
import { WEB_TRANSLATIONS } from "./model.ts";
import { ReaderSiteHeader } from "./site-header.tsx";
import { ReaderSidebar } from "./sidebar.tsx";
import { PassageControls } from "./passage-controls.tsx";
import { ChapterGutterControls } from "./chapter-navigation.tsx";
import { ReadingPreferences } from "./preferences.tsx";
import { SearchPanel } from "./search-panel.tsx";
import { PassageDisplay } from "./passage-display.tsx";
import { ReaderAside } from "./passage-aside.tsx";
import { ReaderFooter } from "./footer.tsx";
import { ReaderAvailability } from "./availability.tsx";
import { ReaderStatus } from "./status.tsx";
import { useReaderSession } from "./use-reader-session.ts";
import { useReaderReset } from "./use-reader-reset.ts";
import { LocalProfile } from "./local-profile.tsx";
import { BUNDLED_TRANSLATION_ID } from "./model.ts";
import { searchVisibleReaderEdition } from "../reader-edition-read.ts";
import { ReadingPlaceBar } from "./reading-places.tsx";
import { defaultLocalProfile } from "../local-profile.ts";
import { YouPage } from "./you-page.tsx";

export function ReaderApplication() {
  const searchRequestRef = useRef<(() => void) | null>(null);
  const session = useReaderSession(() => searchRequestRef.current?.());
  const reset = useReaderReset(session);
  const { state, translationSwitch, libraryRef, storage, focus, navigate, switchTranslation, openSearchResult } = session;
  const { storedReaderState, readerStateCode } = storage;
  const { searchOpen, setSearchOpen, searchButtonRef, passageHeadingRef, closeSearch } = focus;
  const [youOpen, setYouOpen] = useState(false);
  const [sidebarOpen, setSidebarOpen] = useState(false);
  const menuButtonRef = useRef<HTMLButtonElement>(null);
  const youButtonRef = useRef<HTMLButtonElement>(null);
  const youPresentationGenerationRef = useRef(0);
  const [returnFocus, setReturnFocus] = useState<"reader" | "you" | null>(null);
  const closeYou = (returnToTrigger: boolean) => {
    youPresentationGenerationRef.current += 1;
    session.cancelProfileReference();
    setYouOpen(false); setReturnFocus(returnToTrigger ? "you" : "reader");
  };
  const openYou = () => {
    if (!youOpen) youPresentationGenerationRef.current += 1;
    setReturnFocus(null); setSearchOpen(false); setSidebarOpen(false); setYouOpen(true);
  };
  const openReaderSearch = () => {
    if (youOpen) closeYou(false);
    // Search owns focus when it opens; do not restore the Reader heading after its input autofocuses.
    setReturnFocus(null);
    setSearchOpen(true);
  };
  searchRequestRef.current = openReaderSearch;
  useEffect(() => {
    if (youOpen || !returnFocus) return;
    const target = returnFocus === "you" ? youButtonRef.current : passageHeadingRef.current
      ?? document.querySelector<HTMLElement>(".unavailable-state h1");
    if (target) { target.focus(); target.scrollIntoView({ block: "start" }); setReturnFocus(null); }
  }, [youOpen, returnFocus, state.kind, passageHeadingRef]);
  const closeSidebar = useCallback(() => setSidebarOpen(false), []);
  const [isOnline, setIsOnline] = useState(() => navigator.onLine);
  useEffect(() => {
    const reportOnline = () => setIsOnline(true);
    const reportOffline = () => setIsOnline(false);
    window.addEventListener("online", reportOnline);
    window.addEventListener("offline", reportOffline);
    return () => {
      window.removeEventListener("online", reportOnline);
      window.removeEventListener("offline", reportOffline);
    };
  }, []);

  const youPresentationGeneration = youPresentationGenerationRef.current;
  if (youOpen) return (<div className="reader reader-you">
    <SkipLink target="you-heading" />
    <ReaderSiteHeader youOpen onYou={openYou} onRead={() => closeYou(false)} youButtonRef={youButtonRef}
      onSearch={openReaderSearch} onMenu={() => { closeYou(false); setSidebarOpen(true); }}
      searchButtonRef={searchButtonRef} menuButtonRef={menuButtonRef} />
    <main className="you-main"><YouPage key={youPresentationGeneration} storage={storage} defaultTranslationID={BUNDLED_TRANSLATION_ID}
      isCurrentPresentation={() => youPresentationGenerationRef.current === youPresentationGeneration}
      availableEditionIDs={(libraryRef.current?.availableTranslations ?? WEB_TRANSLATIONS).map(({ id }) => id)}
      current={state.kind === "ready" ? { translationID: state.passage.translation.identity, target: state.passage.target } : null}
      isOnline={isOnline} onOpenReference={session.openProfileReference} onClose={closeYou} /></main>
  </div>);
  if (state.kind !== "ready") return (<ReaderAvailability session={session} reset={reset} onYou={openYou} youButtonRef={youButtonRef} />);
  const { passage } = state;
  return (
    <div className={`reader${sidebarOpen ? " sidebar-open" : ""}`}>
      <SkipLink target="passage-reference" />
      <ReaderSiteHeader onYou={openYou} youButtonRef={youButtonRef}
        onSearch={openReaderSearch} onMenu={() => setSidebarOpen((open) => !open)} searchButtonRef={searchButtonRef} menuButtonRef={menuButtonRef} />
      <div className="reader-grid">
        <ReaderSidebar passage={passage} onNavigate={navigate} onClose={closeSidebar} open={sidebarOpen} triggerRef={menuButtonRef} />
        <main className="reader-main">
          {!isOnline ? <p className="offline-state" role="status">Offline. Scripture already loaded in this tab remains readable.</p> : null}
          {libraryRef.current?.retentionAvailable === false ? <p role="status">Browser storage is unavailable. Scripture remains readable in this tab; offline restart is unavailable.</p> : null}
          <div className="reader-toolbar">
            <PassageControls passage={passage} translations={libraryRef.current?.availableTranslations ?? WEB_TRANSLATIONS}
              onNavigate={navigate} onTranslationChange={(id) => void switchTranslation(id)} translationSwitching={translationSwitch.kind === "loading"} />
            <div className="reader-tools" aria-label="Reader tools">
              <ReadingPreferences presentation={storedReaderState.presentation} onPresentationChange={storage.updatePresentation} />
              <LocalProfile storage={storage} defaultTranslationID={BUNDLED_TRANSLATION_ID}
                availableEditionIDs={(libraryRef.current?.availableTranslations ?? WEB_TRANSLATIONS).map(({ id }) => id)} onOpenReference={session.openProfileReference} />
            </div>
          </div>
          <ReadingPlaceBar places={storedReaderState.profile?.readingPlaces ?? []}
            current={{ translationID: passage.translation.identity, target: passage.target }}
            bookNames={new Map(passage.navigation.testaments.flatMap(({ books }) => books).map(({ id, name }) => [id, name]))}
            editionNames={new Map((libraryRef.current?.availableTranslations ?? WEB_TRANSLATIONS).map(({ id, name }) => [id, name]))}
            prepare={storage.prepareReadingPlace}
            onChange={(intent) => storage.changeReadingPlace(intent, BUNDLED_TRANSLATION_ID)}
            undo={storage.readingPlaceUndo} onUndo={(id) => storage.undoReadingPlace(id, BUNDLED_TRANSLATION_ID)}
            onOpen={session.openProfileReference} />
          <ChapterGutterControls passage={passage} onNavigate={navigate} searchOpen={searchOpen} />
          {searchOpen ? <SearchPanel key={passage.translation.identity} passage={passage} onClose={closeSearch} onOpen={openSearchResult}
            onSearch={(query, scope) => {
              const library = libraryRef.current;
              if (!library) throw new FixtureLoadError("DELIVERY_FAILED");
              return searchVisibleReaderEdition(library, passage.translation.identity, query, scope);
            }} /> : null}
          <PassageDisplay key={`${passage.translation.identity}:${passage.route}`} passage={passage} passageHeadingRef={passageHeadingRef}
            highlights={storedReaderState.profile?.highlights ?? []} onHighlightChange={(references, color) => storage.updateHighlights(references, color, BUNDLED_TRANSLATION_ID)}
            profile={storedReaderState.profile ?? defaultLocalProfile()} onSaveChange={(mutation) => storage.updateSavedVerses(mutation, BUNDLED_TRANSLATION_ID)} />
          <ReaderStatus translationSwitch={translationSwitch} readerStateCode={readerStateCode}
            localDataResetCode={reset.localDataResetCode} switchTranslation={switchTranslation} />
        </main>
        <ReaderAside passage={passage} onNavigate={navigate} />
        <ReaderFooter passage={passage} readerStateCode={readerStateCode} translationSwitch={translationSwitch} eraseAllLocalData={reset.eraseAllLocalData} resetResult={reset.lastResetResult} />
      </div>
    </div>
  );
}
