import { SiteFooter } from "../components/site/shell.ts";
import { PrivacySupportPanel, type LocalDataResetResult } from "../privacy-support-view.tsx";
import type { FixturePassage } from "../fixture-reader.ts";
import type { TranslationSwitchState } from "./model.ts";

export function ReaderFooter({ passage, readerStateCode, translationSwitch, eraseAllLocalData, resetResult = null }: {
  passage: FixturePassage;
  readerStateCode: string | null;
  translationSwitch: TranslationSwitchState;
  eraseAllLocalData: () => Promise<LocalDataResetResult>;
  resetResult?: LocalDataResetResult | null;
}) {
  return (
    <SiteFooter className="reader-footer">
    <PrivacySupportPanel
      storageAvailable={readerStateCode === null}
      integrityVerified
      errorCode={
        readerStateCode
          ?? (translationSwitch.kind === "failed" ? translationSwitch.code : null)
      }
      onEraseAllLocalData={eraseAllLocalData}
      resetResult={resetResult}
    />
    <dl className="details" aria-label="Translation details">
    <div><dt>Translation</dt><dd>{passage.translation.name}</dd></div>
    <div><dt>Edition</dt><dd>{passage.translation.edition}</dd></div>
    <div><dt>Rights</dt><dd>{passage.translation.requiredNotice}</dd></div>
    {passage.translation.identity === "dra-1899" && <div><dt>Numbering</dt><dd>Douay–Rheims chapter and verse numbering; Psalms may differ from other editions.</dd></div>}
    </dl>
    <a href="https://wlkr.si">
      <picture>
        <source srcSet="/brand/part-of-wlkr-si-dark.svg" media="(prefers-color-scheme: dark)" />
        <img src="/brand/part-of-wlkr-si-light.svg" alt="Part of WLKR.SI" width="184" height="32" />
      </picture>
    </a>
    </SiteFooter>
  );
}
