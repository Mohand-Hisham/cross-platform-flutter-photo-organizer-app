import { randomBytes } from "node:crypto";
import { initializeApp as initAdmin } from "firebase-admin/app";
import { getAuth as adminAuth } from "firebase-admin/auth";
import { getFirestore as adminFirestore } from "firebase-admin/firestore";
import { getStorage as adminStorage } from "firebase-admin/storage";
import { initializeApp } from "firebase/app";
import { connectAuthEmulator, createUserWithEmailAndPassword, getAuth } from "firebase/auth";
import { connectFirestoreEmulator, getFirestore } from "firebase/firestore";
import { connectFunctionsEmulator, getFunctions, httpsCallable } from "firebase/functions";
import { connectStorageEmulator, getStorage, ref, uploadBytes } from "firebase/storage";
import { expect } from "vitest";

const projectId = "demo-tessera";
const storageBucket = `${projectId}.appspot.com`;
process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= "127.0.0.1:9099";
process.env.FIREBASE_STORAGE_EMULATOR_HOST ??= "127.0.0.1:9199";
initAdmin({ projectId, storageBucket });
export const admin = { db: adminFirestore(), auth: adminAuth(), bucket: adminStorage().bucket() };

export type User = Awaited<ReturnType<typeof newUser>>;

/** A real signed-in client, talking to the emulators the way the app does. */
export async function newUser({ profile = true } = {}) {
  const tag = "u" + randomBytes(5).toString("hex");
  const app = initializeApp({ projectId, apiKey: "demo", storageBucket }, tag);
  const auth = getAuth(app), db = getFirestore(app), storage = getStorage(app), fns = getFunctions(app);
  connectAuthEmulator(auth, "http://127.0.0.1:9099", { disableWarnings: true });
  connectFirestoreEmulator(db, "127.0.0.1", 8080);
  connectStorageEmulator(storage, "127.0.0.1", 9199);
  connectFunctionsEmulator(fns, "127.0.0.1", 5001);
  const email = `${tag}@example.com`;
  const { user } = await createUserWithEmailAndPassword(auth, email, "correct-horse-1");
  const call = async <T = any>(name: string, data: unknown = {}) => (await httpsCallable(fns, name)(data)).data as T;
  if (profile) await call("completeProfile", { username: tag, displayName: `User ${tag}`, acceptedTerms: true });
  return { uid: user.uid, username: tag, email, user, auth, db, storage, call };
}

export async function makeStaff(u: User, role: "admin" | "moderator") {
  await admin.db.doc(`accounts/${u.uid}`).update({ role });
  await admin.auth.setCustomUserClaims(u.uid, { role });
  await u.user.getIdToken(true);
}

export const bytes = (n = 64) => new Uint8Array(randomBytes(n));
export const put = (u: User, path: string, data = bytes(), contentType = "image/jpeg", customMetadata = {}) =>
  uploadBytes(ref(u.storage, path), data, { contentType, customMetadata });

export async function denied(p: Promise<unknown>, code = /permission-denied|unauthorized/) {
  const err = await p.then(() => null, (e) => e);
  expect(err, "expected the request to be refused").not.toBeNull();
  expect(String(err.code)).toMatch(code);
}

export async function until<T>(read: () => Promise<T>, ok: (v: T) => boolean, ms = 15_000): Promise<T> {
  const end = Date.now() + ms;
  for (;;) {
    const v = await read();
    if (ok(v)) return v;
    if (Date.now() > end) throw new Error(`Timed out. Last value: ${JSON.stringify(v)}`);
    await new Promise((r) => setTimeout(r, 120));
  }
}

export async function sendShare(from: User, to: User, count = 2, extra: object = {}) {
  const items = Array.from({ length: count }, (_, i) => ({ name: `IMG_${i}.jpg`, kind: "photo", width: 40, height: 30, takenAt: 1.7e12 }));
  const s = await from.call("createShare", { recipientId: to.uid, kind: "photos", items, ...extra });
  await Promise.all(s.itemIds.flatMap((id: string) =>
    ["original", "thumb"].map((v) => put(from, `shares/${from.uid}/${s.shareId}/${id}/${v}`))));
  const { status } = await from.call("finalizeShare", { shareId: s.shareId });
  return { ...s, status } as { shareId: string; conversationId: string; itemIds: string[]; status: string };
}
