import { fail } from "./guards";

export function str(v: unknown, name: string, { min = 1, max = 200 } = {}): string {
  if (typeof v !== "string") throw fail("invalid-argument", `${name} is required.`);
  const s = v.trim();
  if (s.length < min || s.length > max) throw fail("invalid-argument", `${name} must be ${min}–${max} characters.`);
  return s;
}
export const optStr = (v: unknown, name: string, max: number) =>
  v === undefined || v === null || v === "" ? null : str(v, name, { max });

/** Firestore document ids only: never lets a caller smuggle a path segment. */
export function id(v: unknown, name: string): string {
  if (typeof v !== "string" || !/^[A-Za-z0-9_-]{1,140}$/.test(v)) throw fail("invalid-argument", `${name} is not valid.`);
  return v;
}
export function int(v: unknown, name: string, min: number, max: number): number {
  if (typeof v !== "number" || !Number.isInteger(v) || v < min || v > max) {
    throw fail("invalid-argument", `${name} must be a whole number from ${min} to ${max}.`);
  }
  return v;
}
export function oneOf<T extends string>(v: unknown, name: string, options: readonly T[]): T {
  if (!options.includes(v as T)) throw fail("invalid-argument", `${name} is not valid.`);
  return v as T;
}
const RESERVED = new Set(["admin", "administrator", "moderator", "support", "help", "tessera", "official", "system", "root", "security"]);
export function username(v: unknown): string {
  const s = String(v ?? "").trim().toLowerCase();
  if (!/^[a-z][a-z0-9_]{2,19}$/.test(s)) {
    throw fail("invalid-argument", "Usernames are 3–20 characters, start with a letter, and use letters, numbers or underscores.");
  }
  if (RESERVED.has(s)) throw fail("already-exists", "That username isn't available.");
  return s;
}
export const conversationId = (a: string, b: string) => [a, b].sort().join("_");
