import { PROTESTANT_66 } from "./canon.ts";

export type CanonID = "protestant-66" | "catholic-73";

export const CATHOLIC_73 = [
  ...PROTESTANT_66.slice(0, 16),
  ["TOB", "Tobit"], ["JDT", "Judith"], PROTESTANT_66[16],
  ["1MA", "1 Maccabees"], ["2MA", "2 Maccabees"],
  ...PROTESTANT_66.slice(17, 22),
  ["WIS", "Wisdom"], ["SIR", "Sirach"],
  ...PROTESTANT_66.slice(22, 25), ["BAR", "Baruch"],
  ...PROTESTANT_66.slice(25),
] as const;

const profiles = {
  "protestant-66": { books: PROTESTANT_66, oldTestamentCount: 39, label: "66-book Protestant canon" },
  "catholic-73": { books: CATHOLIC_73, oldTestamentCount: 46, label: "73-book Catholic canon" },
} as const;

export function canonProfile(id: unknown) {
  return id === "protestant-66" || id === "catholic-73" ? profiles[id] : undefined;
}

export function canonMatches(id: unknown, bookIDs: readonly string[]): boolean {
  const profile = canonProfile(id);
  return profile !== undefined && bookIDs.length === profile.books.length
    && bookIDs.every((bookID, index) => bookID === profile.books[index]![0]);
}
