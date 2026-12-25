import { collection, deleteDoc, doc, getDoc, getDocs, limit, query, serverTimestamp, setDoc, updateDoc, where } from "firebase/firestore";
import { getBytes, ref } from "firebase/storage";
import { beforeAll, describe, expect, it } from "vitest";
import { admin, denied, makeStaff, newUser, put, sendShare, until, User } from "./helpers";

const HASH = "a".repeat(64);
let alice: User, bob: User, eve: User, boss: User;

beforeAll(async () => {
  [alice, bob, eve, boss] = await Promise.all([newUser(), newUser(), newUser(), newUser()]);
  await makeStaff(boss, "admin");
});

describe("cloud backup is private", () => {
  it("refuses uploads until the user opts in, then indexes them", async () => {
    const path = `users/${alice.uid}/media/${HASH}/original`;
    await denied(put(alice, path));
    await updateDoc(doc(alice.db, `accounts/${alice.uid}`), {
      backup: { enabled: true, videos: true, wifiOnly: true, consentedAt: serverTimestamp() },
    });
    await put(alice, path, new Uint8Array(500), "image/jpeg", { name: "beach.jpg", width: "10", height: "20", takenAt: "1700000000000" });
    const media = await until(() => getDoc(doc(alice.db, `users/${alice.uid}/media/${HASH}`)), (d) => d.exists());
    expect(media.data()).toMatchObject({ name: "beach.jpg", size: 500, width: 10, kind: "photo" });
    expect((await getDoc(doc(alice.db, `accounts/${alice.uid}`))).get("usedBytes")).toBe(500);
  });

  it("keeps everyone else out, administrators included", async () => {
    for (const other of [bob, boss]) {
      await denied(getBytes(ref(other.storage, `users/${alice.uid}/media/${HASH}/original`)));
      await denied(getDoc(doc(other.db, `users/${alice.uid}/media/${HASH}`)));
      await denied(getDocs(collection(other.db, `users/${alice.uid}/media`)));
      await denied(getDoc(doc(other.db, `accounts/${alice.uid}`)));
    }
  });

  it("rejects writes into someone else's space, bad types, and over-quota uploads", async () => {
    await denied(put(bob, `users/${alice.uid}/media/${"b".repeat(64)}/original`));
    await denied(put(alice, `users/${alice.uid}/media/${"b".repeat(64)}/original`, undefined, "text/html"));
    await denied(put(alice, `users/${alice.uid}/media/not-a-hash/original`));
    await admin.db.doc(`accounts/${alice.uid}`).update({ quotaBytes: 600 });
    await denied(put(alice, `users/${alice.uid}/media/${"c".repeat(64)}/original`, new Uint8Array(200)));
    await admin.db.doc(`accounts/${alice.uid}`).update({ quotaBytes: 1e9 });
  });

  it("deletes files and gives the space back", async () => {
    expect(await alice.call("deleteCloudMedia", { hashes: [HASH, HASH] })).toEqual({ deleted: 1 });
    expect((await getDoc(doc(alice.db, `accounts/${alice.uid}`))).get("usedBytes")).toBe(0);
    await expect(getBytes(ref(alice.storage, `users/${alice.uid}/media/${HASH}/original`))).rejects.toThrow();
  });
});

describe("accounts can't be tampered with", () => {
  it("blocks self-promotion, quota changes and username hijacking", async () => {
    const account = doc(eve.db, `accounts/${eve.uid}`);
    await denied(updateDoc(account, { role: "admin" }));
    await denied(updateDoc(account, { quotaBytes: 1e15 }));
    await denied(updateDoc(account, { usedBytes: -5000 }));
    await denied(updateDoc(doc(eve.db, `users/${eve.uid}`), { username: alice.username }));
    await denied(setDoc(doc(eve.db, `usernames/hacked`), { uid: eve.uid }));
    await denied(updateDoc(doc(eve.db, `users/${alice.uid}`), { displayName: "pwned" }));
    await denied(eve.call("changeUsername", { username: alice.username }), /already-exists/);
    await denied(eve.call("changeUsername", { username: "admin" }), /already-exists/);
  });

  it("lets people edit their own profile and be found by username", async () => {
    await updateDoc(doc(eve.db, `users/${eve.uid}`), { displayName: "Eve" });
    const found = await getDocs(query(collection(bob.db, "users"), where("searchable", "==", true), where("username", "==", eve.username), limit(20)));
    expect(found.docs.map((d) => d.id)).toEqual([eve.uid]);
    await denied(getDocs(collection(bob.db, "users"))); // No bulk export.
  });

  it("refuses admin functions to ordinary users", async () => {
    for (const fn of ["adminOverview", "adminListUsers", "adminSetUserStatus", "adminSetUserRole", "adminSetQuota", "adminDeleteUser", "adminResolveReport"]) {
      await denied(eve.call(fn, { uid: bob.uid, reportId: "x", status: "suspended", role: "admin" }), /permission-denied/);
    }
  });
});

describe("conversations and shares are private to their members", () => {
  it("hides them from outsiders and administrators", async () => {
    const s = await sendShare(alice, bob);
    for (const other of [eve, boss]) {
      await denied(getDoc(doc(other.db, `conversations/${s.conversationId}`)));
      await denied(getDocs(collection(other.db, `conversations/${s.conversationId}/messages`)));
      await denied(getDoc(doc(other.db, `shares/${s.shareId}`)));
      await denied(getDocs(collection(other.db, `shares/${s.shareId}/items`)));
      await denied(getBytes(ref(other.storage, `shares/${alice.uid}/${s.shareId}/${s.itemIds[0]}/original`)));
    }
  });

  it("stops members forging messages, receipts or shares", async () => {
    const { conversationId: cid, shareId } = await sendShare(alice, bob);
    const msg = (senderId: string, extra = {}) => ({ kind: "text", senderId, text: "hi", createdAt: serverTimestamp(), ...extra });
    await denied(setDoc(doc(alice.db, `conversations/${cid}/messages/f1`), msg(bob.uid)));
    await denied(setDoc(doc(alice.db, `conversations/${cid}/messages/f2`), msg(alice.uid, { kind: "share" })));
    await denied(setDoc(doc(eve.db, `conversations/${cid}/messages/f3`), msg(eve.uid)));
    const convo = doc(alice.db, `conversations/${cid}`);
    await denied(updateDoc(convo, { [`readAt.${bob.uid}`]: serverTimestamp() }));
    await denied(updateDoc(convo, { members: [alice.uid, eve.uid] }));
    await updateDoc(convo, { [`readAt.${alice.uid}`]: serverTimestamp(), [`unread.${alice.uid}`]: 0 });
    await denied(updateDoc(doc(bob.db, `shares/${shareId}`), { status: "accepted" }));
    await denied(deleteDoc(doc(bob.db, `shares/${shareId}`)));
  });
});
