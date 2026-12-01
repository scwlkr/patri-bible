import type { FixturePassage, FixtureTranslationID, SignedFixtureTranslationLibrary } from "./fixture-reader.ts";
import type { ProfileReference } from "./local-profile.ts";
import { openReaderTargetInTranslation } from "./reader-state.ts";
import type { LatestReaderOperationCoordinator } from "./reader-operation.ts";

export type ProfileReferenceOpenResult =
  | { kind: "opened" }
  | { kind: "unavailable"; code: string }
  | { kind: "interrupted" };

export async function openProfileReferenceSafely(reference: ProfileReference, controls: {
  library: SignedFixtureTranslationLibrary;
  operations: LatestReaderOperationCoordinator;
  isResetting: () => boolean;
  currentPassage?: FixturePassage;
  persistPassage: (passage: FixturePassage, signal: AbortSignal) => Promise<void>;
  commitPassage: (passage: FixturePassage) => void;
}): Promise<ProfileReferenceOpenResult> {
  if (controls.isResetting()) return { kind: "interrupted" };
  controls.library.cancelPendingSelection();
  let outcome: ProfileReferenceOpenResult = { kind: "interrupted" };
  const committed = await controls.operations.run(
    () => openReaderTargetInTranslation(controls.library, reference.translationID as FixtureTranslationID, reference.target),
    async (opened, isCurrent, signal) => {
      if (controls.isResetting() || !isCurrent()) return;
      if (opened.kind === "unavailable") {
        outcome = { kind: "unavailable", code: opened.code };
        return;
      }
      try { await controls.persistPassage(opened.passage, signal); }
      catch (error) {
        const prior = controls.currentPassage;
        if (prior && isCurrent() && !controls.isResetting() && !signal.aborted
          && controls.library.activeTranslationID !== prior.translation.identity) {
          // Use the existing signed activation path; its generation guards stop
          // restoration from replacing a newer navigation or reset.
          await openReaderTargetInTranslation(controls.library, prior.translation.identity as FixtureTranslationID, prior.target);
        }
        if (!isCurrent() || controls.isResetting() || signal.aborted) return;
        throw error;
      }
      if (signal.aborted || controls.isResetting() || !isCurrent()) return;
      controls.commitPassage(opened.passage);
      outcome = { kind: "opened" };
    },
  );
  return committed ? outcome : { kind: "interrupted" };
}

export function profileReferenceOpenError(result: Exclude<ProfileReferenceOpenResult, { kind: "opened" }>): string {
  return result.kind === "interrupted"
    ? "Opening was interrupted. Your personal reference is kept; choose it again when ready."
    : `This saved passage could not open (${result.code}). Your current Reader stays in place and the original reference is kept.`;
}
