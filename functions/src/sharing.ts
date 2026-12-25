import { FieldValue } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { bucket, callable, db } from "./core/firebase";
import { fail, rateLimit, requireActive } from "./core/guards";
import { bump } from "./core/stats";
import { id, int, oneOf, optStr, str } from "./core/validate";
import { ensureConversation } from "./messaging";

export const MAX_ITEMS = 100;
export const sharePrefix = (ownerId: string, shareId: string) => `shares/${ownerId}/${shareId}/`;

export async function deleteShareContent(ownerId: string, shareId: string) {
  await bucket().deleteFiles({ prefix: sharePrefix(ownerId, shareId) });
  const items = await db.collection(`shares/${shareId}/items`).get();
  const batch = db.batch();
  items.docs.forEach((d) => batch.delete(d.ref));
  await batch.commit();
}

/** Step 1 of 3: authorises the share and reserves its upload slots. */
export const createShare = onCall(callable, async (req) => {
  const uid = await requireActive(req);
  const recipientId = id(req.data?.recipientId, "Recipient");
  const kind = oneOf(req.data?.kind, "Kind", ["photos", "album"] as const);
  const title = kind === "album" ? str(req.data?.title, "Album name", { max: 80 }) : null;
  const note = optStr(req.data?.note, "Note", 500);
  const raw = req.data?.items;
  if (!Array.isArray(raw) || raw.length < 1 || raw.length > MAX_ITEMS) {
    throw fail("invalid-argument", `Choose between 1 and ${MAX_ITEMS} items.`);
  }
  const items = raw.map((it, i) => ({
    name: str(it?.name, "File name", { max: 255 }),
    kind: oneOf(it?.kind, "Item kind", ["photo", "video"] as const),
    width: int(it?.width ?? 0, "Width", 0, 100_000),
    height: int(it?.height ?? 0, "Height", 0, 100_000),
    durationMs: int(it?.durationMs ?? 0, "Duration", 0, 24 * 3600_000),
    takenAt: it?.takenAt == null ? null : int(it.takenAt, "Date", -4e12, 4e12),
    order: i,
  }));
  await rateLimit(uid, "share", 120, 3600_000);
  const conversationId = await ensureConversation(uid, recipientId);

  const ref = db.collection("shares").doc();
  const batch = db.batch();
  batch.create(ref, {
    ownerId: uid, recipientId, conversationId, kind, title, note,
    itemCount: items.length, status: "uploading", underReview: false, bytes: 0,
    createdAt: FieldValue.serverTimestamp(), respondedAt: null,
  });
  const itemIds = items.map((it) => {
    const itemRef = ref.collection("items").doc();
    batch.create(itemRef, { ...it, size: 0, contentType: null });
    return itemRef.id;
  });
  await batch.commit();
  return { shareId: ref.id, conversationId, itemIds };
});

/** Step 2 is the client's uploads. Step 3 verifies them and delivers the share. */
export const finalizeShare = onCall({ ...callable, timeoutSeconds: 120, memory: "512MiB" }, async (req) => {
  const uid = await requireActive(req);
  const shareId = id(req.data?.shareId, "Share");
  const ref = db.doc(`shares/${shareId}`);
  const share = await ref.get();
  if (!share.exists || share.get("ownerId") !== uid) throw fail("not-found", "That share doesn't exist.");
  if (share.get("status") !== "uploading") return { status: share.get("status") }; // Retried call.

  const [items, [files]] = await Promise.all([
    ref.collection("items").get(),
    bucket().getFiles({ prefix: sharePrefix(uid, shareId) }),
  ]);
  const byPath = new Map(files.map((f) => [f.name, f]));
  const missing: string[] = [];
  let bytes = 0;
  const updates = items.docs.map((d) => {
    const original = byPath.get(`${sharePrefix(uid, shareId)}${d.id}/original`);
    const thumb = byPath.get(`${sharePrefix(uid, shareId)}${d.id}/thumb`);
    if (!original || !thumb) missing.push(d.id);
    const size = Number(original?.metadata.size ?? 0);
    bytes += size;
    return { ref: d.ref, size, contentType: original?.metadata.contentType ?? null };
  });
  if (missing.length) throw fail("failed-precondition", "Some photos haven't finished uploading.", { missing });

  const recipientId = share.get("recipientId") as string;
  const conversationId = await ensureConversation(uid, recipientId); // Re-check blocks before delivery.
  const status = await db.runTransaction(async (tx) => {
    const [fresh, trusted] = await Promise.all([tx.get(ref), tx.get(db.doc(`users/${recipientId}/contacts/${uid}`))]);
    if (fresh.get("status") !== "uploading") return fresh.get("status") as string;
    const next = trusted.get("autoAccept") === true ? "accepted" : "pending";
    const now = FieldValue.serverTimestamp();
    updates.forEach((u) => tx.update(u.ref, { size: u.size, contentType: u.contentType }));
    tx.update(ref, { status: next, bytes, createdAt: now, respondedAt: next === "accepted" ? now : null });
    tx.create(db.doc(`conversations/${conversationId}/messages/${shareId}`), {
      kind: "share", senderId: uid, shareId, count: items.size,
      albumTitle: share.get("title"), text: share.get("note"), createdAt: now,
    });
    bump({ shares: 1, itemsShared: items.size }, tx);
    return next;
  });
  return { status };
});

export const respondToShare = onCall(callable, async (req) => {
  const uid = await requireActive(req);
  const shareId = id(req.data?.shareId, "Share");
  const accept = req.data?.accept === true;
  const ref = db.doc(`shares/${shareId}`);
  const ownerId = await db.runTransaction(async (tx) => {
    const share = await tx.get(ref);
    if (!share.exists || share.get("recipientId") !== uid) throw fail("not-found", "That share doesn't exist.");
    const status = share.get("status");
    // Declining later removes something already accepted; a decline is final because its files are gone.
    if (status !== "pending" && !(status === "accepted" && !accept)) {
      throw fail("failed-precondition", "This share is no longer available.");
    }
    tx.update(ref, { status: accept ? "accepted" : "declined", respondedAt: FieldValue.serverTimestamp() });
    if (accept && req.data?.autoAccept === true) {
      tx.set(db.doc(`users/${uid}/contacts/${share.get("ownerId")}`), { autoAccept: true, createdAt: FieldValue.serverTimestamp() });
    }
    return share.get("underReview") ? null : (share.get("ownerId") as string);
  });
  if (!accept && ownerId) await deleteShareContent(ownerId, shareId);
  return { ok: true };
});

/** The sender takes a share back. Files go immediately unless a report still needs them. */
export const revokeShare = onCall(callable, async (req) => {
  const uid = await requireActive(req);
  const shareId = id(req.data?.shareId, "Share");
  const ref = db.doc(`shares/${shareId}`);
  const share = await ref.get();
  if (!share.exists || share.get("ownerId") !== uid) throw fail("not-found", "That share doesn't exist.");
  if (share.get("status") === "uploading") {
    await deleteShareContent(uid, shareId);
    await ref.delete();
    return { ok: true };
  }
  if (share.get("status") !== "removed") await ref.update({ status: "revoked", respondedAt: FieldValue.serverTimestamp() });
  if (!share.get("underReview")) await deleteShareContent(uid, shareId);
  return { ok: true };
});
