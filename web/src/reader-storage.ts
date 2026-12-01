import { defaultReaderState, type ReaderStateBackend, type StoredReaderState } from "./reader-state.ts";
import { decodeStoredReaderState, encodeStoredReaderState, ReaderStateStorageError } from "./reader-state-codec.ts";

export interface ReaderStamp { epoch: string; version: number }
export interface ReaderMutationGuard extends ReaderStamp { raw: string | null }
export interface AcknowledgedReaderMutation {
  state: StoredReaderState;
  before: ReaderMutationGuard;
  after: ReaderMutationGuard;
}

export class ReaderStorageConflict extends Error {
  constructor(readonly code: "INTERRUPTED" | "LIMIT" | "STORAGE") { super(code); }
}

export function sameReaderMutationGuard(left: ReaderMutationGuard | null, right: ReaderMutationGuard | null): boolean {
  if (!left || !right) return left === right;
  return left.epoch === right.epoch && left.version === right.version && left.raw === right.raw;
}

export class IndexedDBReaderStateBackend implements ReaderStateBackend {
  private database: Promise<IDBDatabase> | undefined;
  private guard: ReaderMutationGuard | null = null;
  private readonly changes = typeof BroadcastChannel === "undefined"
    ? null : new BroadcastChannel("patri-bible-local-reader");

  constructor(private readonly factory: IDBFactory | undefined, private readonly defaultTranslationID: string) {}

  get currentStamp(): ReaderStamp | null {
    return this.guard && { epoch: this.guard.epoch, version: this.guard.version };
  }
  get currentGuard(): ReaderMutationGuard | null {
    return this.guard && { ...this.guard };
  }

  private open(): Promise<IDBDatabase> {
    const factory = this.factory;
    if (!factory) return Promise.reject(new ReaderStateStorageError("READER_STATE_UNAVAILABLE"));
    this.database ??= new Promise<IDBDatabase>((resolve, reject) => {
      const request = factory.open("patri-bible-local-reader", 1);
      request.onupgradeneeded = () => request.result.createObjectStore("reader");
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    }).catch((error) => {
      this.database = undefined;
      throw error;
    });
    return this.database;
  }

  private initial(): ReaderMutationGuard {
    return { epoch: crypto.randomUUID(), version: 0, raw: null };
  }

  private async transaction<T>(operation: (
    current: ReaderMutationGuard, store: IDBObjectStore,
  ) => { result: T; guard: ReaderMutationGuard }, signal?: AbortSignal): Promise<T> {
    const database = await this.open();
    if (signal?.aborted) throw new ReaderStorageConflict("INTERRUPTED");
    return new Promise<T>((resolve, reject) => {
      const transaction = database.transaction("reader", "readwrite");
      const store = transaction.objectStore("reader");
      const request = store.get("state");
      let outcome: { result: T; guard: ReaderMutationGuard } | undefined;
      let failure: unknown;
      const abort = () => {
        try { transaction.abort(); } catch { /* The transaction has already settled. */ }
      };
      signal?.addEventListener("abort", abort, { once: true });
      request.onsuccess = () => {
        try {
          const current: ReaderMutationGuard = request.result ?? this.initial();
          if (!request.result) store.put(current, "state");
          outcome = operation(current, store);
        } catch (error) {
          failure = error;
          abort();
        }
      };
      transaction.oncomplete = () => {
        signal?.removeEventListener("abort", abort);
        if (!outcome) {
          reject(new ReaderStateStorageError("READER_STATE_UNAVAILABLE"));
          return;
        }
        this.guard = outcome.guard;
        resolve(outcome.result);
      };
      transaction.onabort = () => {
        signal?.removeEventListener("abort", abort);
        reject(failure ?? transaction.error ?? new ReaderStorageConflict("INTERRUPTED"));
      };
    });
  }

  read(): Promise<string | null> {
    return this.transaction((guard) => ({ result: guard.raw, guard }));
  }
  async write(raw: string, signal?: AbortSignal): Promise<void> {
    const expected = this.currentGuard;
    const state = decodeStoredReaderState(raw);
    if (!state) throw new ReaderStateStorageError("READER_STATE_CORRUPT");
    if (!expected) throw new ReaderStorageConflict("INTERRUPTED");
    await this.mutateAcknowledged(() => state, signal, expected.epoch, expected);
  }
  async mutate(update: (state: StoredReaderState, stamp?: ReaderStamp) => StoredReaderState | null,
               signal?: AbortSignal, epoch?: string): Promise<StoredReaderState | null> {
    return (await this.mutateAcknowledged(update, signal, epoch))?.state ?? null;
  }
  async mutateAcknowledged(update: (state: StoredReaderState, stamp?: ReaderStamp) => StoredReaderState | null,
                           signal?: AbortSignal, epoch?: string, expected?: ReaderMutationGuard): Promise<AcknowledgedReaderMutation | null> {
    const receipt = await this.transaction((before, store) => {
      if ((epoch && before.epoch !== epoch) || (expected && !sameReaderMutationGuard(before, expected))) {
        throw new ReaderStorageConflict("INTERRUPTED");
      }
      const state = update(decodeStoredReaderState(before.raw) ?? defaultReaderState(), before);
      if (!state) return { result: null, guard: before };
      const after = { epoch: before.epoch, version: before.version + 1,
        raw: encodeStoredReaderState(state, this.defaultTranslationID) };
      store.put(after, "state");
      return { result: { state, before, after }, guard: after };
    }, signal);
    if (receipt) this.changes?.postMessage({ epoch: receipt.after.epoch, version: receipt.after.version });
    return receipt;
  }
  async clear(): Promise<void> {
    const stamp = await this.transaction((_, store) => {
      const guard = this.initial();
      store.put(guard, "state");
      return { result: { epoch: guard.epoch, version: guard.version }, guard };
    });
    this.changes?.postMessage(stamp);
  }
  subscribe(listener: (stamp: ReaderStamp) => void): () => void {
    const handle = (event: MessageEvent<ReaderStamp>) => listener(event.data);
    this.changes?.addEventListener("message", handle);
    return () => this.changes?.removeEventListener("message", handle);
  }
}
