import { FieldValue } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { onObjectFinalized } from "firebase-functions/v2/storage";
import { bucket, callable, db } from "./core/firebase";
import { fail, requireActive } from "./core/guards";
import { bump } from "./core/stats";

const BACKUP = /^users\/([^/]+)\/media\/([a-f0-9]{64})\/original$/;
const num = (v?: string) => (v && Number.isFinite(Number(v)) ? Number(v) : 0);

/** Indexes a finished backup upload. Sizes come from Storage, never from the client. */
export const onBackupUploaded = onObjectFinalized(async (event) => {
  const match = BACKUP.exec(event.data.name);
  if (!match) return;
  const [, uid, hash] = match;
  const meta = event.data.metadata ?? {};
  const size = Number(event.data.size);
  const doc = db.doc(`users/${uid}/media/${hash}`);
  const orphan = await db.runTransaction(async (tx) => {
    const [existing, account] = await Promise.all([tx.get(doc), tx.get(db.doc(`accounts/${uid}`))]);
    if (!account.exists) return true; // Account was deleted mid-upload.
    if (existing.exists) return false; // Redelivered event.
    tx.create(doc, {
      hash, size,
      name: (meta.name ?? "photo").slice(0, 255),
      contentType: event.data.contentType ?? "application/octet-stream",
      kind: event.data.contentType?.startsWith("video/") ? "video" : "photo",
      width: num(meta.width), height: num(meta.height), durationMs: num(meta.durationMs),
      takenAt: num(meta.takenAt), uploadedAt: FieldValue.serverTimestamp(),
    });
    tx.update(account.ref, { usedBytes: FieldValue.increment(size), mediaCount: FieldValue.increment(1) });
    bump({ uploads: 1, bytesUploaded: size }, tx);
    return false;
  });
  if (orphan) await bucket().deleteFiles({ prefix: `users/${uid}/media/${hash}/` });
});

export const deleteCloudMedia = onCall({ ...callable, timeoutSeconds: 120 }, async (req) => {
  const uid = await requireActive(req);
  const hashes = req.data?.hashes;
  if (!Array.isArray(hashes) || !hashes.length || hashes.length > 200 || !hashes.every((h) => /^[a-f0-9]{64}$/.test(h))) {
    throw fail("invalid-argument", "Choose up to 200 items.");
  }
  let deleted = 0;
  for (const hash of new Set<string>(hashes)) {
    await bucket().deleteFiles({ prefix: `users/${uid}/media/${hash}/` });
    deleted += await db.runTransaction(async (tx) => {
      const ref = db.doc(`users/${uid}/media/${hash}`);
      const snap = await tx.get(ref);
      if (!snap.exists) return 0;
      tx.delete(ref);
      tx.update(db.doc(`accounts/${uid}`), {
        usedBytes: FieldValue.increment(-(snap.get("size") as number)),
        mediaCount: FieldValue.increment(-1),
      });
      return 1;
    });
  }
  return { deleted };
});

