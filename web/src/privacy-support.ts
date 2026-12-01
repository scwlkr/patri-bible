import { WEB_PRODUCT_BUILD } from "./build-identity.ts";

export const SUPPORT_ADDRESS = "support@patribible.com";

export const PRIVACY_DISCLOSURES = Object.freeze([
  "Reading and Exact search run in this browser. Search terms are discarded when you close Exact.",
  "Your reading position, highlights, saves, reading places and display choices stay in this browser. Export your local profile for backup or transfer.",
  "Erase All Local Data clears those records and reopens the verified first passage. Exported files stay wherever you saved them.",
  "Support diagnostics are prepared locally for you to review and send from your email app."
]);

export type SupportEvidenceKey =
  | "productBuild"
  | "platformMajor"
  | "coarseDeviceClass"
  | "connectivity"
  | "storage"
  | "integrity"
  | "errorResult";

export interface SupportEvidenceContext {
  userAgent: string;
  coarseDeviceClass: "phone-or-tablet" | "desktop";
  connectivity: "online" | "offline" | "unknown";
  storage: "available" | "unavailable";
  integrity: "verified" | "unavailable";
  errorCode: string | null;
}

export interface SupportEvidenceField {
  key: SupportEvidenceKey;
  label: string;
  value: string;
}

export interface PreparedSupportEvidence {
  readonly fields: readonly SupportEvidenceField[];
}

const preparedPackages = new WeakSet<object>();

function preparedSupportEvidence(fields: SupportEvidenceField[]): PreparedSupportEvidence {
  const prepared = Object.freeze({
    fields: Object.freeze(fields.map((field) => Object.freeze(field))),
  });
  preparedPackages.add(prepared);
  return prepared;
}

function requirePrepared(evidence: PreparedSupportEvidence): void {
  if (!preparedPackages.has(evidence)) throw new TypeError("Support Evidence was not prepared locally");
}

const fieldDefinitions: ReadonlyArray<{
  key: SupportEvidenceKey;
  label: string;
}> = [
  { key: "productBuild", label: "Product / build" },
  { key: "platformMajor", label: "Browser major" },
  { key: "coarseDeviceClass", label: "Device class" },
  { key: "connectivity", label: "Connectivity" },
  { key: "storage", label: "Local storage" },
  { key: "integrity", label: "Corpus integrity" },
  { key: "errorResult", label: "Error result" },
];

function supportErrorResult(code: string | null): string {
  if (code === null) return "None";
  if (["DELIVERY_FAILED", "TRANSLATION_UNAVAILABLE", "TRANSLATION_NOT_INSTALLED"].includes(code)) {
    return "Delivery unavailable";
  }
  if (["READER_STATE_CORRUPT", "READER_STATE_UNAVAILABLE"].includes(code)) {
    return "Local storage unavailable";
  }
  if ([
    "BAD_SIGNATURE",
    "PACKAGE_DIGEST_MISMATCH",
    "MANIFEST_DIGEST_MISMATCH",
    "PASSAGE_TARGET_INVALID",
    "PASSAGE_TARGET_STALE",
  ].includes(code)) {
    return "Corpus verification unavailable";
  }
  return "Other error";
}

export function prepareSupportEvidence(context: SupportEvidenceContext): PreparedSupportEvidence {
  const values: Record<SupportEvidenceKey, string> = {
    productBuild: WEB_PRODUCT_BUILD,
    platformMajor: browserMajorSummary(context.userAgent),
    coarseDeviceClass: context.coarseDeviceClass === "desktop" ? "Desktop" : "Phone or tablet",
    connectivity: context.connectivity === "online"
      ? "Online"
      : context.connectivity === "offline" ? "Offline" : "Unknown",
    storage: context.storage === "available" ? "Available" : "Unavailable",
    integrity: context.integrity === "verified" ? "Verified" : "Unavailable",
    errorResult: supportErrorResult(context.errorCode),
  };
  return preparedSupportEvidence(fieldDefinitions.map(({ key, label }) => ({
    key,
    label,
    value: values[key],
  })));
}

export function removeSupportEvidenceField(
  evidence: PreparedSupportEvidence,
  key: SupportEvidenceKey,
): PreparedSupportEvidence {
  requirePrepared(evidence);
  return preparedSupportEvidence(evidence.fields.filter((field) => field.key !== key));
}

export function supportEvidenceAfterLocalDataReset(
  evidence: PreparedSupportEvidence | null,
  succeeded: boolean,
): PreparedSupportEvidence | null {
  return succeeded ? null : evidence;
}

export function shouldDismissEraseConfirmation(key: string, isErasing: boolean): boolean {
  return key === "Escape" && !isErasing;
}

export function canCancelEraseConfirmation(isErasing: boolean): boolean {
  return !isErasing;
}

export function supportEvidenceDraftURL(evidence: PreparedSupportEvidence): string {
  requirePrepared(evidence);
  const draft = new URL(`mailto:${SUPPORT_ADDRESS}`);
  draft.searchParams.set("subject", "Patri Bible Support");
  draft.searchParams.set(
    "body",
    ["Support Evidence (prepared locally)", ...evidence.fields.map(({ label, value }) => (
      `${label}: ${value}`
    ))].join("\n"),
  );
  return draft.href;
}

export function browserMajorSummary(userAgent: string): string {
  const browser = [
    ["Edge", /Edg\/(\d+)/u],
    ["Chrome", /(?:Chrome|CriOS)\/(\d+)/u],
    ["Firefox", /(?:Firefox|FxiOS)\/(\d+)/u],
    ["Safari", /Version\/(\d+).*Safari/u],
  ] as const;
  const browserResult = browser.find(([, pattern]) => pattern.test(userAgent));
  return browserResult
    ? `${browserResult[0]} ${browserResult[1].exec(userAgent)?.[1] ?? "major unavailable"}`
    : "Browser major unavailable";
}
