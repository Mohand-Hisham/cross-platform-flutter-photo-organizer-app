import { FieldValue } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { callable, db } from "./core/firebase";
import { audit, fail, rateLimit, requireActive, requireStaff } from "./core/guards";
import { bump } from "./core/stats";
import { id, oneOf, optStr } from "./core/validate";
import { applyStatus } from "./admin";
import { deleteShareContent } from "./sharing";

export const REASONS = ["nudity", "minor_safety", "harassment", "violence", "spam", "impersonation", "other"] as const;

/**
 * Reports a person or a share. Reporting a share is the ONLY thing that opens its photos to
 * moderators, and only for as long as the report is open. The app says so before submitting.
 */
export const reportContent = onCall(callable, async (req) => {
  const uid = await requireActive(req);
  const targetType = oneOf(req.data?.targetType, "Target", ["share", "user"] as const);
  const targetId = id(req.data?.targetId, "Target");
  const reason = oneOf(req.data?.reason, "Reason", REASONS);
  const details = optStr(req.data?.details, "Details", 1000);
  await rateLimit(uid, "report", 30, 24 * 3600_000);

  const reportRef = db.doc(`reports/${targetType}_${targetId}_${uid}`);
  await db.runTransaction(async (tx) => {
    const existing = await tx.get(reportRef);
    if (existing.exists && existing.get("status") === "open") throw fail("already-exists", "You've already reported this.");
    let reportedUid = targetId;
    if (targetType === "share") {
      const share = await tx.get(db.doc(`shares/${targetId}`));
      if (!share.exists || share.get("recipientId") !== uid) throw fail("not-found", "That share doesn't exist.");
      if (share.get("status") !== "accepted" && share.get("status") !== "pending") {
        throw fail("failed-precondition", "This share is no longer available.");
      }
      reportedUid = share.get("ownerId");
      tx.update(share.ref, { underReview: true });
    } else {
      if (targetId === uid) throw fail("invalid-argument", "You can't report yourself.");
      if (!(await tx.get(db.doc(`users/${targetId}`))).exists) throw fail("not-found", "That person doesn't exist.");
    }
    tx.set(reportRef, {
      targetType, targetId, reportedUid, reporterId: uid, reason, details,
      status: "open", resolution: null, resolvedBy: null, resolvedAt: null, note: null,
      createdAt: FieldValue.serverTimestamp(),
    });
    bump({ reports: 1 }, tx);
  });
  return { ok: true };
});

export const adminResolveReport = onCall(callable, async (req) => {
  const staff = await requireStaff(req);
  const reportId = id(req.data?.reportId, "Report");
  const action = oneOf(req.data?.action, "Action", ["dismiss", "remove_content", "suspend_user"] as const);
  const note = optStr(req.data?.note, "Note", 1000);
  const ref = db.doc(`reports/${reportId}`);
  const report = await ref.get();
  if (!report.exists) throw fail("not-found", "That report doesn't exist.");
  if (report.get("status") !== "open") throw fail("failed-precondition", "This report is already resolved.");
  const isShare = report.get("targetType") === "share";
  if (action === "remove_content" && !isShare) throw fail("invalid-argument", "There's no content to remove.");

  if (action === "suspend_user") await applyStatus(staff, req.auth!.token.role, report.get("reportedUid"), "suspended", note);
  await ref.update({ status: "resolved", resolution: action, resolvedBy: staff, resolvedAt: FieldValue.serverTimestamp(), note });

  if (isShare) {
    const shareId = report.get("targetId") as string;
    const share = await db.doc(`shares/${shareId}`).get();
    if (share.exists) {
      const remove = action !== "dismiss";
      // Moderator access to the photos ends here, whichever way it was decided.
      await share.ref.update({ underReview: false, ...(remove ? { status: "removed" } : {}) });
      if (remove || share.get("status") === "revoked" || share.get("status") === "declined") {
        await deleteShareContent(share.get("ownerId"), shareId);
      }
    }
  }
  await audit(staff, `report.${action}`, reportId, { note, reportedUid: report.get("reportedUid") });
  return { ok: true };
});
