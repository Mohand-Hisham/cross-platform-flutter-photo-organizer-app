import { Query, Timestamp } from "firebase-admin/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { db } from "./core/firebase";
import { deleteShareContent } from "./sharing";

const ago = (days: number) => Timestamp.fromMillis(Date.now() - days * 86_400_000);

async function drain(q: Query) {
  for (;;) {
    const page = await q.limit(300).get();
    if (page.empty) return;
    const batch = db.batch();
    page.docs.forEach((d) => batch.delete(d.ref));
    await batch.commit();
  }
}

/** Shares whose sender never finished uploading would otherwise leave photos behind. */
export async function purgeAbandonedShares() {
  const stale = await db.collection("shares").where("status", "==", "uploading").where("createdAt", "<", ago(1)).limit(200).get();
  for (const s of stale.docs) {
    await deleteShareContent(s.get("ownerId"), s.id);
    await s.ref.delete();
  }
  return stale.size;
}

export const nightlyCleanup = onSchedule({ schedule: "every day 03:20", timeoutSeconds: 540 }, async () => {
  await purgeAbandonedShares();
  await drain(db.collection("processedEvents").where("at", "<", ago(7)));
  await drain(db.collectionGroup("devices").where("updatedAt", "<", ago(120)));
});
