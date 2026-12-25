import { FieldValue, Timestamp } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { auth, bucket, callable, db, defaultQuotaGb } from "./core/firebase";
import { fail, rateLimit, requireActive, requireUid } from "./core/guards";
import { bump } from "./core/stats";
import { str, username } from "./core/validate";

/** First-run setup: claims a username and creates the public and private records together. */
export const completeProfile = onCall(callable, async (req) => {
  const uid = requireUid(req);
  const name = username(req.data?.username);
  const displayName = str(req.data?.displayName, "Name", { max: 40 });
  if (req.data?.acceptedTerms !== true) throw fail("failed-precondition", "Please accept the terms to continue.");
  await db.runTransaction(async (tx) => {
    const [taken, existing] = await Promise.all([tx.get(db.doc(`usernames/${name}`)), tx.get(db.doc(`users/${uid}`))]);
    if (existing.exists) throw fail("already-exists", "Your profile is already set up.");
    if (taken.exists) throw fail("already-exists", "That username is taken.");
    const now = FieldValue.serverTimestamp();
    tx.create(db.doc(`usernames/${name}`), { uid });
    tx.create(db.doc(`users/${uid}`), { username: name, displayName, avatarVersion: 0, searchable: true, createdAt: now });
    tx.create(db.doc(`accounts/${uid}`), {
      email: req.auth!.token.email ?? null,
      status: "active",
      role: null,
      usedBytes: 0,
      mediaCount: 0,
      quotaBytes: defaultQuotaGb.value() * 1024 ** 3,
      backup: { enabled: false, scope: "selected", videos: true, wifiOnly: true, consentedAt: null },
      notifications: { shares: true, messages: true },
      termsAcceptedAt: now,
      createdAt: now,
      lastActiveAt: now,
    });
    bump({ signups: 1 }, tx);
  });
  return { username: name };
});

export const changeUsername = onCall(callable, async (req) => {
  const uid = await requireActive(req);
  const next = username(req.data?.username);
  await rateLimit(uid, "username", 5, 24 * 3600_000);
  await db.runTransaction(async (tx) => {
    const [taken, user] = await Promise.all([tx.get(db.doc(`usernames/${next}`)), tx.get(db.doc(`users/${uid}`))]);
    const current = user.get("username") as string;
    if (current === next) return;
    if (taken.exists) throw fail("already-exists", "That username is taken.");
    tx.delete(db.doc(`usernames/${current}`));
    tx.create(db.doc(`usernames/${next}`), { uid });
    tx.update(user.ref, { username: next });
  });
  return { username: next };
});

/** Erases everything belonging to an account. Shared with the admin console. */
export async function eraseAccount(uid: string) {
  const user = await db.doc(`users/${uid}`).get();
  const [convos, owned, received] = await Promise.all([
    db.collection("conversations").where("members", "array-contains", uid).get(),
    db.collection("shares").where("ownerId", "==", uid).get(),
    db.collection("shares").where("recipientId", "==", uid).get(),
  ]);
  // Stop new writes first, so nothing is added behind the deletion.
  await db.doc(`accounts/${uid}`).set({ status: "deleting" }, { merge: true });
  await Promise.all([
    bucket().deleteFiles({ prefix: `users/${uid}/` }),
    bucket().deleteFiles({ prefix: `avatars/${uid}/` }),
    bucket().deleteFiles({ prefix: `shares/${uid}/` }),
    ...received.docs.map((s) => bucket().deleteFiles({ prefix: `shares/${s.get("ownerId")}/${s.id}/` })),
  ]);
  for (const d of [...convos.docs, ...owned.docs, ...received.docs]) await db.recursiveDelete(d.ref);
  const limits = await db.collection("rateLimits").where("uid", "==", uid).get();
  await Promise.all(limits.docs.map((d) => d.ref.delete()));
  await db.recursiveDelete(db.doc(`users/${uid}`));
  const name = user.get("username") as string | undefined;
  if (name) await db.doc(`usernames/${name}`).delete();
  await db.doc(`accounts/${uid}`).delete();
  await auth.deleteUser(uid).catch((e) => {
    if (e.code !== "auth/user-not-found") throw e;
  });
  await bump({ deletions: 1 });
}

export const deleteAccount = onCall({ ...callable, timeoutSeconds: 540, memory: "512MiB" }, async (req) => {
  const uid = requireUid(req);
  const authTime = Number(req.auth!.token.auth_time) * 1000;
  if (Timestamp.now().toMillis() - authTime > 10 * 60_000) {
    throw fail("failed-precondition", "Sign in again to confirm it's you.", { reason: "recent-login-required" });
  }
  await eraseAccount(uid);
  return { ok: true };
});
