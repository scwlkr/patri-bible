import CorpusVerifier

/// Candidate reads must not navigate the active session. Persist before publishing
/// the candidate, and recheck the root's navigation/reset generation at each seam.
@MainActor
func openNativeProfileReferenceSafely(
    _ reference: NativeReaderResume,
    openCandidate: (NativeReaderResume) async -> NativeReaderState,
    isCurrent: () -> Bool,
    persistResume: (NativeReaderResume) throws -> Void,
    commitState: (NativeReaderState) -> Void
) async -> String? {
    let interrupted = "Opening was interrupted. Your current Reader and original reference are kept; try again when ready."
    guard isCurrent() else { return interrupted }
    let candidate = await openCandidate(reference)
    guard isCurrent() else { return interrupted }
    guard case let .ready(passage) = candidate else {
        return "This passage is unavailable in \(reference.translationID). Its original reference is kept; opening it needs the exact edition and passage."
    }
    guard passage.translation.id == reference.translationID, passage.target == reference.target.passageTarget else {
        return "This passage does not match the original reference. Your current Reader stays in place."
    }
    guard let target = NativeStoredPassageTarget(passageTarget: passage.target),
          let resume = NativeReaderResume(translationID: passage.translation.id, target: target) else {
        return "This passage has an invalid reference. Your current Reader stays in place."
    }
    do { try persistResume(resume) }
    catch { return "The reading position could not be saved. Your current Reader and original reference are kept." }
    guard isCurrent() else { return interrupted }
    commitState(candidate)
    return nil
}
