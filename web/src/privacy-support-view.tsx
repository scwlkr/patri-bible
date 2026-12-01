import { Disclosure } from "./components/ui/disclosure.tsx";
import { Button } from "./components/ui/button.ts";
import { useEffect, useRef, useState } from "react";

import {
  PRIVACY_DISCLOSURES,
  SUPPORT_ADDRESS,
  canCancelEraseConfirmation,
  prepareSupportEvidence,
  removeSupportEvidenceField,
  shouldDismissEraseConfirmation,
  supportEvidenceAfterLocalDataReset,
  supportEvidenceDraftURL,
  type PreparedSupportEvidence,
} from "./privacy-support.ts";

export type LocalDataResetResult =
  | { succeeded: true }
  | { succeeded: false; code: string };

export function PrivacySupportPanel({
  storageAvailable,
  integrityVerified,
  errorCode,
  onEraseAllLocalData,
  resetResult = null,
}: {
  storageAvailable: boolean;
  integrityVerified: boolean;
  errorCode: string | null;
  onEraseAllLocalData: () => Promise<LocalDataResetResult>;
  resetResult?: LocalDataResetResult | null;
}) {
  const [evidence, setEvidence] = useState<PreparedSupportEvidence | null>(null);
  const [isConfirmingErase, setIsConfirmingErase] = useState(false);
  const [isErasing, setIsErasing] = useState(false);
  const [eraseResult, setEraseResult] = useState<LocalDataResetResult | null>(resetResult);
  const confirmationHeadingRef = useRef<HTMLHeadingElement>(null);
  const eraseButtonRef = useRef<HTMLButtonElement>(null);
  const shouldRestoreEraseFocusRef = useRef(false);
  useEffect(() => { setEraseResult(resetResult); }, [resetResult]);

  useEffect(() => {
    if (isConfirmingErase) confirmationHeadingRef.current?.focus();
    if (!isConfirmingErase && shouldRestoreEraseFocusRef.current) {
      shouldRestoreEraseFocusRef.current = false;
      eraseButtonRef.current?.focus();
    }
  }, [isConfirmingErase]);

  const closeEraseConfirmation = () => {
    shouldRestoreEraseFocusRef.current = true;
    setIsConfirmingErase(false);
  };

  const prepareEvidence = () => {
    setEvidence(prepareSupportEvidence({
      userAgent: navigator.userAgent,
      coarseDeviceClass: window.matchMedia("(max-width: 48rem)").matches
        ? "phone-or-tablet"
        : "desktop",
      connectivity: navigator.onLine ? "online" : "offline",
      storage: storageAvailable ? "available" : "unavailable",
      integrity: integrityVerified ? "verified" : "unavailable",
      errorCode,
    }));
  };

  const confirmErase = async () => {
    setIsErasing(true);
    setEraseResult(null);
    const result = await onEraseAllLocalData();
    setEraseResult(result);
    setEvidence((current) => supportEvidenceAfterLocalDataReset(current, result.succeeded));
    setIsErasing(false);
    closeEraseConfirmation();
  };

  return (
    <Disclosure className="privacy-support" dismissible={!isErasing} open={resetResult ? true : undefined}>
      <summary>Privacy &amp; Support</summary>
      <section className="reader-panel privacy-support-panel" aria-labelledby="privacy-support-heading">
        <h2 id="privacy-support-heading">Privacy &amp; Support</h2>
        <div className="privacy-summary" aria-label="Privacy summary available offline">
          {PRIVACY_DISCLOSURES.map((paragraph) => <p key={paragraph}>{paragraph}</p>)}
        </div>
        <nav className="privacy-links" aria-label="Privacy and support links">
          <a href="https://patribible.com/privacy">Full Privacy Policy</a>
          <a href="https://patribible.com/privacy#choices">Privacy Choices</a>
          <a href="https://patribible.com/support">Support Page</a>
          <a href={`mailto:${SUPPORT_ADDRESS}`}>Email Support</a>
        </nav>

        <section aria-labelledby="support-evidence-heading">
          <h3 id="support-evidence-heading">Support Evidence</h3>
          <p>
            Prepare every bounded field locally, remove any field, then use the separate Include in
            Email action. Nothing is uploaded or stored by Patri Bible automatically.
          </p>
          {evidence ? (
            <>
              <dl className="support-evidence-preview">
                {evidence.fields.map((field) => (
                  <div key={field.key} data-support-evidence-field={field.key}>
                    <dt>{field.label}</dt>
                    <dd>{field.value}</dd>
                    <dd>
                      <Button variant="surface"
                        type="button"
                        onClick={() => setEvidence(removeSupportEvidenceField(evidence, field.key))}
                        aria-label={`Remove ${field.label}`}
                      >
                        Remove
                      </Button>
                    </dd>
                  </div>
                ))}
              </dl>
              <a className="support-email-draft" href={supportEvidenceDraftURL(evidence)}>
                Include in Email
              </a>
              <p className="support-control-note">
                This opens an unsent draft. Your default mail app retains the final Send control.
              </p>
            </>
          ) : (
            <Button variant="surface" type="button" onClick={prepareEvidence}>Prepare Support Evidence</Button>
          )}
        </section>

        <section aria-labelledby="local-data-heading">
          <h3 id="local-data-heading">Local data</h3>
          <p>
            Erase your local profile, versioned IndexedDB Reader State, in-memory reading state while preserving
            authenticated lifecycle authority. KJV returns only if that authority still permits it;
            otherwise Scripture remains unavailable. This is irreversible in this browser.
          </p>
          <Button variant="surface"
            ref={eraseButtonRef}
            type="button"
            className="destructive-button"
            disabled={isErasing}
            onClick={() => setIsConfirmingErase(true)}
          >
            Erase All Local Data
          </Button>
          {isConfirmingErase ? (
            <div
              className="erase-confirmation"
              role="group"
              aria-labelledby="erase-confirmation-heading"
              aria-describedby="erase-confirmation-description"
              onKeyDown={(event) => {
                if (!shouldDismissEraseConfirmation(event.key, isErasing)) return;
                event.preventDefault();
                event.stopPropagation();
                closeEraseConfirmation();
              }}
            >
              <h3 id="erase-confirmation-heading" ref={confirmationHeadingRef} tabIndex={-1}>
                Erase All Local Data?
              </h3>
              <p id="erase-confirmation-description">
                Permanently remove your local profile, saved passage, Bookmarks, display choices, and local Reader
                State from this browser, discard the active corpus, and reload verified KJV defaults.
                Exported profile files stay wherever you saved them.
                Exported copies stay wherever you saved them.
              </p>
              <div className="erase-confirmation-actions">
                <Button variant="surface"
                  type="button"
                  disabled={!canCancelEraseConfirmation(isErasing)}
                  onClick={closeEraseConfirmation}
                >
                  Cancel
                </Button>
                <Button variant="surface"
                  type="button"
                  className="destructive-button"
                  disabled={isErasing}
                  onClick={() => void confirmErase()}
                >
                  {isErasing ? "Erasing…" : "Confirm Erase All Local Data"}
                </Button>
              </div>
            </div>
          ) : null}
          {eraseResult ? (
            <p
              className="erase-status"
              role={eraseResult.succeeded ? "status" : "alert"}
              aria-live="polite"
            >
              {eraseResult.succeeded
                ? "All local data was erased. Patri Bible returned to KJV first-launch defaults."
                : `Local data could not be fully erased. The reset was not reported as complete. ${eraseResult.code}`}
            </p>
          ) : null}
        </section>
      </section>
    </Disclosure>
  );
}
