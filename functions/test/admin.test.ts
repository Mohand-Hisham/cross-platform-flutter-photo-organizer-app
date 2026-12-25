import { collection, doc, getDoc, getDocs } from "firebase/firestore";
import { signInWithEmailAndPassword } from "firebase/auth";
import { getBytes, ref } from "firebase/storage";
import { beforeAll, describe, expect, it } from "vitest";
import { admin, denied, makeStaff, newUser, sendShare, User } from "./helpers";

let boss: User, mod: User;
beforeAll(async () => {
  [boss, mod] = await Promise.all([newUser(), newUser()]);
  await makeStaff(boss, "admin"); await makeStaff(mod, "moderator");
});

describe("moderation", () => {
  it("opens a share to moderators only while its report is open", async () => {
    const [a, b] = await Promise.all([newUser(), newUser()]);
    const s = await sendShare(a, b);
    const photo = () => getBytes(ref(mod.storage, `shares/${a.uid}/${s.shareId}/${s.itemIds[0]}/original`));
    await denied(photo());
    await denied(a.call("reportContent", { targetType: "share", targetId: s.shareId, reason: "spam" }), /not-found/);
    await b.call("reportContent", { targetType: "share", targetId: s.shareId, reason: "harassment", details: "Please look" });
    await denied(b.call("reportContent", { targetType: "share", targetId: s.shareId, reason: "spam" }), /already-exists/);
    expect((await photo()).byteLength).toBe(64);
    expect((await getDocs(collection(mod.db, `shares/${s.shareId}/items`))).size).toBe(2);
    await denied(getDocs(collection(mod.db, `conversations/${s.conversationId}/messages`))); // Never the chat.

    // Taking the share back can't destroy evidence, but does cut off the recipient.
    await a.call("revokeShare", { shareId: s.shareId });
    expect((await photo()).byteLength).toBe(64);

    await mod.call("adminResolveReport", { reportId: `share_${s.shareId}_${b.uid}`, action: "remove_content", note: "Removed" });
    await denied(photo());
    expect((await admin.bucket.getFiles({ prefix: `shares/${a.uid}/${s.shareId}/` }))[0]).toHaveLength(0);
    const log = await admin.db.collection("auditLogs").where("target", "==", `share_${s.shareId}_${b.uid}`).get();
    expect(log.docs[0].get("action")).toBe("report.remove_content");
  });

  it("closes access again when a report is dismissed, leaving the share intact", async () => {
    const [a, b] = await Promise.all([newUser(), newUser()]);
    const s = await sendShare(a, b);
    await b.call("respondToShare", { shareId: s.shareId, accept: true });
    await b.call("reportContent", { targetType: "share", targetId: s.shareId, reason: "other" });
    await mod.call("adminResolveReport", { reportId: `share_${s.shareId}_${b.uid}`, action: "dismiss" });
    const path = `shares/${a.uid}/${s.shareId}/${s.itemIds[0]}/original`;
    await denied(getBytes(ref(mod.storage, path)));
    expect((await getBytes(ref(b.storage, path))).byteLength).toBe(64);
  });
});

describe("administration", () => {
  it("suspends and restores accounts", async () => {
    const u = await newUser();
    await mod.call("adminSetUserStatus", { uid: u.uid, status: "suspended", note: "Spam" });
    await denied(u.call("openConversation", { uid: boss.uid }), /permission-denied/);
    await denied(signInWithEmailAndPassword(u.auth, u.email, "correct-horse-1"), /user-disabled/);
    await mod.call("adminSetUserStatus", { uid: u.uid, status: "active" });
    await signInWithEmailAndPassword(u.auth, u.email, "correct-horse-1");
  });

  it("separates moderators from admins", async () => {
    const u = await newUser();
    await denied(mod.call("adminSetUserRole", { uid: u.uid, role: "admin" }), /permission-denied/);
    await denied(mod.call("adminSetUserStatus", { uid: boss.uid, status: "suspended" }), /permission-denied/);
    await denied(mod.call("adminDeleteUser", { uid: u.uid }), /permission-denied/);
    await denied(getDocs(collection(mod.db, "auditLogs")));
    await boss.call("adminSetUserRole", { uid: u.uid, role: "moderator" });
    await u.user.getIdToken(true);
    await u.call("adminOverview");
    // Demotion takes effect at once, even though the old token still carries the claim.
    await boss.call("adminSetUserRole", { uid: u.uid, role: null });
    await denied(u.call("adminOverview"), /permission-denied/);
  });

  it("reports totals and finds users", async () => {
    const u = await newUser();
    const o = await boss.call("adminOverview");
    expect(o.users).toBeGreaterThan(2);
    expect(o.days.at(-1).signups).toBeGreaterThan(2);
    expect((await boss.call("adminListUsers", { query: "@" + u.username })).users[0]).toMatchObject({ uid: u.uid, email: u.email, status: "active" });
    expect((await boss.call("adminListUsers", { query: u.email })).users[0].uid).toBe(u.uid);
    const page = await boss.call("adminListUsers");
    expect(page.users.length).toBeGreaterThan(2);
    await boss.call("adminSetQuota", { uid: u.uid, gigabytes: 10 });
    expect((await getDoc(doc(u.db, `accounts/${u.uid}`))).get("quotaBytes")).toBe(10 * 1024 ** 3);
  });
});

describe("account deletion", () => {
  it("erases every trace and frees the username", async () => {
    const [a, b] = await Promise.all([newUser(), newUser()]);
    const s = await sendShare(a, b);
    const r = await sendShare(b, a);
    await a.call("deleteAccount");
    for (const p of [`users/${a.uid}`, `accounts/${a.uid}`, `usernames/${a.username}`, `shares/${s.shareId}`, `shares/${r.shareId}`, `conversations/${s.conversationId}`]) {
      expect((await admin.db.doc(p).get()).exists, p).toBe(false);
    }
    const [left] = await admin.bucket.getFiles({ prefix: `shares/${a.uid}/` });
    expect(left).toHaveLength(0);
    await expect(admin.auth.getUser(a.uid)).rejects.toThrow();
    const c = await newUser({ profile: false });
    await c.call("completeProfile", { username: a.username, displayName: "New", acceptedTerms: true });
  });
});
