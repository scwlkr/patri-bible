import { BrandLockup } from "../components/site/shell.ts";
import { ReaderLoading } from "./loading.tsx";
import { PassageControls } from "./passage-controls.tsx";
import { PrivacySupportPanel } from "../privacy-support-view.tsx";
import { BUNDLED_TRANSLATION_ID, WEB_TRANSLATIONS } from "./model.ts";
import { LocalProfile } from "./local-profile.tsx";
import type { ReaderSession } from "./use-reader-session.ts";
import type { ReaderReset } from "./use-reader-reset.ts";
import type { RefObject } from "react";
import { Button } from "../components/ui/button.ts";

export function UnsupportedBrowser() {
  return (
    <main
      id="unsupported-browser"
      className="centered branded-state unavailable-state"
      data-state="unsupported-browser"
    >
      <BrandLockup />
      <div role="alert">
        <h1>Browser update required</h1>
        <p>This browser cannot safely verify and keep Scripture only in this tab.</p>
        <p>Update Safari or Chrome, then return to Patri Bible.</p>
      </div>
      <nav aria-label="Global information">
        <a className="recovery-button" href="/privacy">Privacy</a>{" "}
        <a className="recovery-button" href="/support">Support</a>
      </nav>
    </main>
  );
}


export function ReaderAvailability({ session, reset, onYou, youButtonRef }: {
  session: ReaderSession; reset: ReaderReset; onYou?: () => void; youButtonRef?: RefObject<HTMLButtonElement | null>;
}) {
  const { state, translationSwitch, storage, libraryRef, navigate, switchTranslation } = session;
  const { readerStateCode } = storage;
  const { localDataResetCode, eraseAllLocalData } = reset;
  if (state.kind === "loading") {
    return <ReaderLoading />;
  }
  if (state.kind === "unavailable") {
    return (
      <main className="centered branded-state unavailable-state">
        <BrandLockup />
        {onYou ? <Button ref={youButtonRef} variant="surface" type="button" onClick={onYou}>You</Button> : null}
        <div role="alert">
          <h1 tabIndex={-1}>Not available in Patri Bible v1</h1>
          <p>The requested passage is unavailable. <code>{state.code}</code></p>
          {state.code === "TRANSLATION_UNAVAILABLE" && storage.storedReaderState.resume ? <p>Your saved position needs {storage.storedReaderState.resume.translationID}. The reference is kept; another edition has not been substituted.</p> : null}
        </div>
        {readerStateCode ? (
          <p className="reader-state-status" role="alert">
            Local Reader State could not be saved. <code>{readerStateCode}</code>
          </p>
        ) : null}
        {localDataResetCode ? (
          <p className="reader-state-status" role="alert">
            Local data could not be fully erased. The reset was not reported as complete. <code>{localDataResetCode}</code>
          </p>
        ) : null}
        {state.recoveryPassage ? (
          <PassageControls
            passage={state.recoveryPassage}
            translations={libraryRef.current?.availableTranslations ?? WEB_TRANSLATIONS}
            onNavigate={navigate}
            onTranslationChange={(translationID) => void switchTranslation(translationID)}
            translationDisabled
            translationSwitching={translationSwitch.kind === "loading"}
          />
        ) : (
          <a className="recovery-button" href="/">Passage navigation</a>
        )}
        <PrivacySupportPanel
          storageAvailable={readerStateCode === null}
          integrityVerified={false}
          errorCode={readerStateCode ?? state.code}
          onEraseAllLocalData={eraseAllLocalData}
          resetResult={reset.lastResetResult}
        />
        <div className="reader-tools">
          <LocalProfile storage={storage} defaultTranslationID={BUNDLED_TRANSLATION_ID}
            availableEditionIDs={(libraryRef.current?.availableTranslations ?? WEB_TRANSLATIONS).map(({ id }) => id)} onOpenReference={session.openProfileReference} />
        </div>
      </main>
    );
  }

  return null;
}
