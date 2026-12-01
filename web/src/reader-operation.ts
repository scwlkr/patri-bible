export class LatestReaderOperationCoordinator {
  private generation = 0;
  private cancellation = new AbortController();

  cancelPending(): void {
    this.generation += 1;
    this.cancellation.abort();
  }

  /** Cancel this owner only; a dismissed surface cannot abort newer navigation. */
  capturePendingCancellation(): () => boolean {
    const generation = this.generation;
    return () => {
      if (generation !== this.generation) return false;
      this.cancelPending();
      return true;
    };
  }

  async run<T>(
    operation: () => Promise<T>,
    commit: (value: T, isCurrent: () => boolean, signal: AbortSignal) => unknown,
  ): Promise<boolean> {
    const generation = ++this.generation;
    this.cancellation.abort();
    const cancellation = new AbortController();
    this.cancellation = cancellation;
    const value = await operation();
    const isCurrent = () => generation === this.generation;
    if (!isCurrent()) return false;
    await commit(value, isCurrent, cancellation.signal);
    return isCurrent();
  }
}
