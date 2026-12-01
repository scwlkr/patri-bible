import { Button } from "../components/ui/button.ts";
import type { TranslationSwitchState } from "./model.ts";
import type { FixtureTranslationID } from "../fixture-reader.ts";

export function ReaderStatus({ translationSwitch, readerStateCode, localDataResetCode, switchTranslation }: {
  translationSwitch: TranslationSwitchState;
  readerStateCode: string | null;
  localDataResetCode: string | null;
  switchTranslation: (id: FixtureTranslationID) => Promise<void>;
}) {
  return <>
      {translationSwitch.kind === "loading" ? (
        <p className="translation-status loading-state" role="status">
          Verifying selected translation…
        </p>
      ) : null}
      {translationSwitch.kind === "failed" ? (
        <div className="translation-status interrupted-state error-state" role="alert">
          <p>Selected translation unavailable. <code>{translationSwitch.code}</code></p>
          <Button variant="surface"
            type="button"
            onClick={() => void switchTranslation(translationSwitch.translationID)}
          >
            Retry translation
          </Button>
        </div>
      ) : null}
      {readerStateCode ? (
        <p className="reader-state-status error-state" role="alert">
          {readerStateCode === "LOCAL_PROFILE_LIMIT"
            ? "This change would exceed the portable profile limit and was not saved. Remove some personal records before adding more."
            : readerStateCode === "PROFILE_SYNC_LIMIT"
              ? "Encrypted sync data would exceed supported limits and was not saved. Previous local records and pending encrypted copies are kept."
            : "Local Reader State could not be saved."} <code>{readerStateCode}</code>
        </p>
      ) : null}
      {localDataResetCode ? (
        <p className="reader-state-status error-state" role="alert">
          Local data could not be fully erased. The reset was not reported as complete. <code>{localDataResetCode}</code>
        </p>
      ) : null}
  </>;
}
