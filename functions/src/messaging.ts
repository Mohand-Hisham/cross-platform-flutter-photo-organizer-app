import { FieldValue } from "firebase-admin/firestore";
import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { onCall } from "firebase-functions/v2/https";
import { callable, db } from "./core/firebase";
import { fail, rateLimit, requireActive } from "./core/guards";
import { notify } from "./core/notify";
import { bump } from "./core/stats";
import { conversationId, id } from "./core/validate";

/** Creates (or returns) the single conversation between two people, enforcing blocks. */
export async function ensureConversation(uid: string, otherId: string): Promise<string> {
  if (uid === otherId) throw fail("invalid-argument", "You can't message yourself.");
  const cid = conversationId(uid, otherId);
  const ref = db.doc(`conversations/${cid}`);
  await db.runTransaction(async (tx) => {
    const [convo, other, blockedMe, iBlocked] = await Promise.all([
      tx.get(ref),
      tx.get(db.doc(`accounts/${otherId}`)),
      tx.get(db.doc(`users/${otherId}/blocks/${uid}`)),
      tx.get(db.doc(`users/${uid}/blocks/${otherId}`)),
    ]);
    if (iBlocked.exists) throw fail("failed-precondition", "Unblock this person to send them photos.");
    // Same answer whether the account is missing, suspended or has blocked the caller.
    if (!other.exists || other.get("status") !== "active" || blockedMe.exists) {
      throw fail("not-found", "This person can't receive photos right now.");
    }
    if (convo.exists) return;
    const now = FieldValue.serverTimestamp();
    tx.create(ref, {
      members: [uid, otherId].sort(),
      blockedBy: [],
      unread: { [uid]: 0, [otherId]: 0 },
      readAt: {},
      deliveredAt: {},
      lastMessage: null,
      createdAt: now,
      updatedAt: now,
    });
  });
  return cid;
}

export const openConversation = onCall(callable, async (req) => {
  const uid = await requireActive(req);
  await rateLimit(uid, "open", 200, 3600_000);
  return { conversationId: await ensureConversation(uid, id(req.data?.uid, "User")) };
});

export const setBlocked = onCall(callable, async (req) => {
  const uid = await requireActive(req);
  const other = id(req.data?.uid, "User");
  const blocked = req.data?.blocked === true;
  if (other === uid) throw fail("invalid-argument", "You can't block yourself.");
  const convo = db.doc(`conversations/${conversationId(uid, other)}`);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(convo);
    const ref = db.doc(`users/${uid}/blocks/${other}`);
    if (blocked) {
      tx.set(ref, { createdAt: FieldValue.serverTimestamp() });
      tx.delete(db.doc(`users/${uid}/contacts/${other}`));
    } else tx.delete(ref);
    if (snap.exists) {
      tx.update(convo, { blockedBy: blocked ? FieldValue.arrayUnion(uid) : FieldValue.arrayRemove(uid) });
    }
  });
  return { ok: true };
});

/** Single place that keeps the conversation summary, unread counts and pushes in step. */
export const onMessageCreated = onDocumentCreated("conversations/{cid}/messages/{mid}", async (event) => {
  const msg = event.data;
  if (!msg) return;
  const { cid } = event.params;
  const senderId = msg.get("senderId") as string;
  const kind = msg.get("kind") as "text" | "share";
  const convoRef = db.doc(`conversations/${cid}`);
  // Events can be delivered twice; the marker makes the counters exactly-once.
  const marker = db.doc(`processedEvents/${event.id}`);
  const recipientId = await db.runTransaction(async (tx) => {
    const [seen, convo] = await Promise.all([tx.get(marker), tx.get(convoRef)]);
    if (seen.exists || !convo.exists) return null;
    const to = (convo.get("members") as string[]).find((m) => m !== senderId)!;
    const last = convo.get("lastMessage");
    const at = msg.get("createdAt");
    tx.create(marker, { at: FieldValue.serverTimestamp() });
    tx.update(convoRef, {
      [`unread.${to}`]: FieldValue.increment(1),
      ...(last && last.at.toMillis() > at.toMillis()
        ? {}
        : {
            updatedAt: at,
            lastMessage: {
              kind, senderId, at,
              text: kind === "text" ? (msg.get("text") as string).slice(0, 120) : (msg.get("text") ?? null),
              count: msg.get("count") ?? 0,
              albumTitle: msg.get("albumTitle") ?? null,
            },
          }),
    });
    bump({ messages: 1 }, tx);
    return to;
  });
  if (!recipientId) return;
  const sender = await db.doc(`users/${senderId}`).get();
  const name = (sender.get("displayName") as string) ?? "Someone";
  const count = (msg.get("count") as number) ?? 0;
  const album = msg.get("albumTitle") as string | null;
  const body =
    kind === "text" ? (msg.get("text") as string)
    : album ? `Shared the album “${album}” with you`
    : `Sent you ${count === 1 ? "a photo" : `${count} photos`}`;
  await notify(recipientId, kind === "text" ? "messages" : "shares", {
    title: name, body,
    data: { type: kind, conversationId: cid, shareId: msg.get("shareId") ?? "" },
  });
});
