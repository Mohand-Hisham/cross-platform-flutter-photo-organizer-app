import { CallableRequest, HttpsError } from "firebase-functions/v2/https";
import { FieldValue } from "firebase-admin/firestore";
import { db } from "./firebase";

export type Role = "admin" | "moderator";
export const fail = (code: ConstructorParameters<typeof HttpsError>[0], message: string, details?: unknown) =>
  new HttpsError(code, message, details);

export function requireUid(req: CallableRequest): string {
  if (!req.auth) throw fail("unauthenticated", "Sign in to continue.");
  return req.auth.uid;
}

/** Signed in, onboarded and not suspended. */
export async function requireActive(req: CallableRequest): Promise<string> {
  const uid = requireUid(req);
  const account = await db.doc(`accounts/${uid}`).get();
  if (!account.exists) throw fail("failed-precondition", "Finish setting up your profile first.");
  if (account.get("status") !== "active") throw fail("permission-denied", "This account is suspended.");
  return uid;
}

export async function requireStaff(req: CallableRequest, ...roles: Role[]): Promise<string> {
  const uid = requireUid(req);
  const allowed: Role[] = roles.length ? roles : ["admin", "moderator"];
  const role = req.auth!.token.role as Role | undefined;
  if (!role || !allowed.includes(role)) throw fail("permission-denied", "You don't have access to this.");
  // Claims can outlive a demotion or suspension by up to an hour; the stored record can't.
  const account = await db.doc(`accounts/${uid}`).get();
  if (account.get("status") !== "active" || account.get("role") !== role) {
    throw fail("permission-denied", "You don't have access to this.");
  }
  return uid;
}

export async function audit(actorId: string, action: string, target: string, detail: Record<string, unknown> = {}) {
  await db.collection("auditLogs").add({ actorId, action, target, detail, createdAt: FieldValue.serverTimestamp() });
}

/** Fixed-window limiter. Keeps a misbehaving client from flooding other people. */
export async function rateLimit(uid: string, key: string, max: number, windowMs: number) {
  const ref = db.doc(`rateLimits/${uid}_${key}`);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const now = Date.now();
    const start = (snap.get("start") as number | undefined) ?? 0;
    const fresh = now - start > windowMs;
    const count = fresh ? 0 : ((snap.get("count") as number) ?? 0);
    if (count >= max) throw fail("resource-exhausted", "You're doing that too often. Try again later.");
    tx.set(ref, { uid, start: fresh ? now : start, count: count + 1 });
  });
}
