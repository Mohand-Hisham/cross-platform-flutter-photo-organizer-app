import { logger } from "firebase-functions/v2";
import { db, messaging } from "./firebase";

const DEAD = new Set([
  "messaging/registration-token-not-registered",
  "messaging/invalid-registration-token",
  "messaging/invalid-argument",
]);

/** Sends a push to every device of a user, honouring preferences and pruning dead tokens. */
export async function notify(
  uid: string,
  kind: "shares" | "messages",
  message: { title: string; body: string; data: Record<string, string> },
) {
  const [account, devices] = await Promise.all([
    db.doc(`accounts/${uid}`).get(),
    db.collection(`users/${uid}/devices`).limit(500).get(),
  ]);
  if (account.get("status") !== "active" || account.get(`notifications.${kind}`) === false || devices.empty) return;
  try {
    const res = await messaging().sendEachForMulticast({
      tokens: devices.docs.map((d) => d.get("token") as string),
      notification: { title: message.title, body: message.body },
      data: message.data,
      android: { priority: "high", notification: { channelId: "sharing", tag: message.data.conversationId } },
      apns: { payload: { aps: { sound: "default", "content-available": 1, threadId: message.data.conversationId } } },
    });
    await Promise.all(
      res.responses.map((r, i) => (!r.success && DEAD.has(r.error?.code ?? "") ? devices.docs[i].ref.delete() : null)),
    );
  } catch (e) {
    // A failed push must never fail the share or message itself.
    logger.warn("push failed", { uid, error: String(e) });
  }
}
