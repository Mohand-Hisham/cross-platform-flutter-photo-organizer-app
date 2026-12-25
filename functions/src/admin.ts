import { AggregateField, Query, Timestamp } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { eraseAccount } from "./account";
import { auth, callable, db } from "./core/firebase";
import { audit, fail, requireStaff, Role } from "./core/guards";
import { id, int, oneOf, optStr } from "./core/validate";

const ms = (t: unknown) => (t instanceof Timestamp ? t.toMillis() : null);

/** Totals only: how many and how much, never what. */
export const adminOverview = onCall(callable, async (req) => {
  await requireStaff(req);
  const accounts = db.collection("accounts");
  const since = (days: number) => Timestamp.fromMillis(Date.now() - days * 86_400_000);
  const count = async (q: Query) => (await q.count().get()).data().count;
  const [totals, suspended, dau, wau, mau, backupOn, shares, pending, openReports, days] = await Promise.all([
    accounts.aggregate({ users: AggregateField.count(), bytes: AggregateField.sum("usedBytes"), media: AggregateField.sum("mediaCount") }).get(),
    count(accounts.where("status", "==", "suspended")),
    count(accounts.where("lastActiveAt", ">=", since(1))),
    count(accounts.where("lastActiveAt", ">=", since(7))),
    count(accounts.where("lastActiveAt", ">=", since(30))),
    count(accounts.where("backup.enabled", "==", true)),
    db.collection("shares").aggregate({ total: AggregateField.count(), bytes: AggregateField.sum("bytes") }).get(),
    count(db.collection("shares").where("status", "==", "pending")),
    count(db.collection("reports").where("status", "==", "open")),
    db.collection("stats/daily/days").orderBy("day", "desc").limit(30).get(),
  ]);
  const t = totals.data(), s = shares.data();
  return {
    users: t.users, suspended, activeDay: dau, activeWeek: wau, activeMonth: mau, backupEnabled: backupOn,
    backupBytes: t.bytes ?? 0, backupItems: t.media ?? 0,
    shares: s.total, sharedBytes: s.bytes ?? 0, pendingShares: pending, openReports,
    days: days.docs.map((d) => d.data()).reverse(),
  };
});

export const adminListUsers = onCall(callable, async (req) => {
  await requireStaff(req);
  const status = req.data?.status ? oneOf(req.data.status, "Status", ["active", "suspended"] as const) : null;
  const search = optStr(req.data?.query, "Search", 100)?.toLowerCase().replace(/^@/, "") ?? null;
  const pageSize = 25;
  let uids: string[];
  let cursor: number | null = null;
  if (search) {
    const [byName, byEmail] = await Promise.all([
      db.collection("users").orderBy("username").startAt(search).endAt(search + "\uf8ff").limit(pageSize).get(),
      db.collection("accounts").where("email", "==", search).limit(5).get(),
    ]);
    uids = [...new Set([...byEmail.docs, ...byName.docs].map((d) => d.id))];
  } else {
    let q: Query = db.collection("accounts").orderBy("createdAt", "desc").limit(pageSize);
    if (status) q = q.where("status", "==", status);
    if (req.data?.cursor) q = q.startAfter(Timestamp.fromMillis(int(req.data.cursor, "Cursor", 0, 4e12)));
    const page = await q.get();
    uids = page.docs.map((d) => d.id);
    if (page.size === pageSize) cursor = ms(page.docs.at(-1)!.get("createdAt"));
  }
  if (!uids.length) return { users: [], cursor: null };
  const [profiles, accounts] = await Promise.all([
    db.getAll(...uids.map((u) => db.doc(`users/${u}`))),
    db.getAll(...uids.map((u) => db.doc(`accounts/${u}`))),
  ]);
  const users = uids.map((uid, i) => {
    const p = profiles[i], a = accounts[i];
    return {
      uid, username: p.get("username") ?? null, displayName: p.get("displayName") ?? null,
      email: a.get("email") ?? null, status: a.get("status"), role: a.get("role") ?? null,
      usedBytes: a.get("usedBytes") ?? 0, quotaBytes: a.get("quotaBytes") ?? 0, mediaCount: a.get("mediaCount") ?? 0,
      createdAt: ms(a.get("createdAt")), lastActiveAt: ms(a.get("lastActiveAt")),
    };
  });
  return { users: status ? users.filter((u) => u.status === status) : users, cursor };
});

/** Suspends or restores. Suspension also ends every session and blocks new sign-ins. */
export async function applyStatus(staff: string, staffRole: Role, uid: string, status: "active" | "suspended", note: string | null) {
  if (uid === staff) throw fail("failed-precondition", "You can't change your own status.");
  const ref = db.doc(`accounts/${uid}`);
  const account = await ref.get();
  if (!account.exists) throw fail("not-found", "That account doesn't exist.");
  if (account.get("role") && staffRole !== "admin") throw fail("permission-denied", "Only an admin can change another staff member.");
  await ref.update({ status });
  await db.doc(`users/${uid}`).update({ searchable: status === "active" });
  await auth.updateUser(uid, { disabled: status === "suspended" });
  if (status === "suspended") await auth.revokeRefreshTokens(uid);
  await audit(staff, `user.${status}`, uid, { note });
}

export const adminSetUserStatus = onCall(callable, async (req) => {
  const staff = await requireStaff(req);
  const status = oneOf(req.data?.status, "Status", ["active", "suspended"] as const);
  await applyStatus(staff, req.auth!.token.role, id(req.data?.uid, "User"), status, optStr(req.data?.note, "Note", 1000));
  return { ok: true };
});

export const adminSetUserRole = onCall(callable, async (req) => {
  const staff = await requireStaff(req, "admin");
  const uid = id(req.data?.uid, "User");
  const role = req.data?.role == null ? null : oneOf(req.data.role, "Role", ["admin", "moderator"] as const);
  if (uid === staff) throw fail("failed-precondition", "You can't change your own role.");
  const ref = db.doc(`accounts/${uid}`);
  if (!(await ref.get()).exists) throw fail("not-found", "That account doesn't exist.");
  await ref.update({ role });
  await auth.setCustomUserClaims(uid, role ? { role } : {});
  await auth.revokeRefreshTokens(uid);
  await audit(staff, "user.role", uid, { role });
  return { ok: true };
});

export const adminSetQuota = onCall(callable, async (req) => {
  const staff = await requireStaff(req, "admin");
  const uid = id(req.data?.uid, "User");
  const gb = int(req.data?.gigabytes, "Quota", 0, 10_000);
  const ref = db.doc(`accounts/${uid}`);
  if (!(await ref.get()).exists) throw fail("not-found", "That account doesn't exist.");
  await ref.update({ quotaBytes: gb * 1024 ** 3 });
  await audit(staff, "user.quota", uid, { gigabytes: gb });
  return { ok: true };
});

export const adminDeleteUser = onCall({ ...callable, timeoutSeconds: 540, memory: "512MiB" }, async (req) => {
  const staff = await requireStaff(req, "admin");
  const uid = id(req.data?.uid, "User");
  if (uid === staff) throw fail("failed-precondition", "Delete your own account from the app.");
  await eraseAccount(uid);
  await audit(staff, "user.deleted", uid);
  return { ok: true };
});
