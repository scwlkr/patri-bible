import { appendFile, readFile } from "node:fs/promises";

import { canonicalJson, sha256Hex } from "./canonical-json.ts";
import { SCHEMA } from "./types.ts";
import type { VerificationCode } from "./verifier.ts";

export interface VerificationEvidenceAttempt {
  consumer: string;
  manifestDigest: string;
  outcome: "accepted" | "rejected";
  code: VerificationCode;
}

export interface EvidenceRecorder {
  append(attempt: VerificationEvidenceAttempt): Promise<void>;
}

export class JsonlEvidenceRecorder implements EvidenceRecorder {
  private readonly path: string;
  private readonly clock: () => string;

  constructor(
    path: string,
    clock: () => string = () => new Date().toISOString(),
  ) {
    this.path = path;
    this.clock = clock;
  }

  async append(attempt: VerificationEvidenceAttempt): Promise<void> {
    let existing = "";
    try {
      existing = await readFile(this.path, "utf8");
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code !== "ENOENT") throw error;
    }
    if (existing.length > 0 && !existing.endsWith("\n")) {
      throw new Error("Existing evidence ledger is not newline-terminated");
    }
    const lines = existing.split("\n").filter((line) => line.length > 0);
    for (const line of lines) JSON.parse(line);
    const previousEventDigest = lines.length === 0
      ? null
      : await sha256Hex(new TextEncoder().encode(lines.at(-1)!));
    const row = canonicalJson({
      schemaVersion: SCHEMA.evidence,
      sequence: lines.length + 1,
      recordedAt: this.clock(),
      consumer: attempt.consumer,
      manifestDigest: attempt.manifestDigest,
      outcome: attempt.outcome,
      code: attempt.code,
      previousEventDigest,
    });
    await appendFile(this.path, `${row}\n`, { encoding: "utf8", flag: "a" });
  }
}
