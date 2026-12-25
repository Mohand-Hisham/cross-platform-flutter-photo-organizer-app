import { FieldValue, Transaction, WriteBatch } from "firebase-admin/firestore";
import { db } from "./firebase";

type Counter = "signups" | "shares" | "itemsShared" | "messages" | "uploads" | "bytesUploaded" | "reports" | "deletions";

/** Aggregate counters only. Nothing here identifies a person or a photo. */
export function bump(counters: Partial<Record<Counter, number>>, writer?: Transaction | WriteBatch) {
  const day = new Date().toISOString().slice(0, 10);
  const ref = db.doc(`stats/daily/days/${day}`);
  const data: Record<string, unknown> = { day };
  for (const [k, v] of Object.entries(counters)) data[k] = FieldValue.increment(v);
  if (writer) return void (writer as WriteBatch).set(ref, data, { merge: true });
  return ref.set(data, { merge: true });
}
