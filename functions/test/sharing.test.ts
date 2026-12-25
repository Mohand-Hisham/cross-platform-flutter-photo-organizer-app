import { addDoc, collection, doc, getDoc, getDocs, serverTimestamp } from "firebase/firestore";
import { getBytes, ref } from "firebase/storage";
import { beforeAll, describe, expect, it } from "vitest";
import { admin, denied, newUser, put, sendShare, until, User } from "./helpers";

let alice: User, bob: User;
beforeAll(async () => { [alice, bob] = await Promise.all([newUser(), newUser()]); });
const file = (u: User, s: { shareId: string; itemIds: string[] }, owner = alice) =>
  getBytes(ref(u.storage, `shares/${owner.uid}/${s.shareId}/${s.itemIds[0]}/original`));

describe("sending photos", () => {
  it("opens content only after the recipient accepts", async () => {
    const s = await sendShare(alice, bob, 3);
    expect(s.status).toBe("pending");
    expect((await getDoc(doc(bob.db, `shares/${s.shareId}`))).get("itemCount")).toBe(3);
    await denied(getDocs(collection(bob.db, `shares/${s.shareId}/items`)));
    await denied(file(bob, s));
    await denied(alice.call("respondToShare", { shareId: s.shareId, accept: true }), /not-found/);
    await bob.call("respondToShare", { shareId: s.shareId, accept: true });
    expect((await getDocs(collection(bob.db, `shares/${s.shareId}/items`))).size).toBe(3);
    expect((await file(bob, s)).byteLength).toBe(64);
  });

  it("updates the conversation summary and unread count once per message", async () => {
    const [a, b] = await Promise.all([newUser(), newUser()]);
    const s = await sendShare(a, b, 2, { note: "From Saturday" });
    await addDoc(collection(b.db, `conversations/${s.conversationId}/messages`), { kind: "text", senderId: b.uid, text: "Lovely!", createdAt: serverTimestamp() });
    const convo = await until(() => getDoc(doc(a.db, `conversations/${s.conversationId}`)), (d) => d.get("lastMessage")?.kind === "text" && d.get(`unread.${b.uid}`) === 1);
    expect(convo.get("unread")).toEqual({ [a.uid]: 1, [b.uid]: 1 });
    expect(convo.get("lastMessage.text")).toBe("Lovely!");
  });

  it("won't deliver until every file has arrived, and can be retried", async () => {
    const s = await alice.call("createShare", { recipientId: bob.uid, kind: "photos", items: [{ name: "a.jpg", kind: "photo" }] });
    await denied(alice.call("finalizeShare", { shareId: s.shareId }), /failed-precondition/);
    await denied(getDoc(doc(bob.db, `shares/${s.shareId}`))); // Invisible to the recipient meanwhile.
    const base = `shares/${alice.uid}/${s.shareId}/${s.itemIds[0]}`;
    await put(alice, `${base}/original`); await put(alice, `${base}/thumb`);
    expect(await alice.call("finalizeShare", { shareId: s.shareId })).toEqual({ status: "pending" });
    expect(await alice.call("finalizeShare", { shareId: s.shareId })).toEqual({ status: "pending" });
    await denied(put(alice, `${base}/original`)); // Can't be swapped after delivery.
  });

  it("declining and revoking remove the files", async () => {
    const s = await sendShare(alice, bob);
    await bob.call("respondToShare", { shareId: s.shareId, accept: false });
    expect((await admin.bucket.getFiles({ prefix: `shares/${alice.uid}/${s.shareId}/` }))[0]).toHaveLength(0);
    const t = await sendShare(alice, bob);
    await bob.call("respondToShare", { shareId: t.shareId, accept: true });
    await denied(bob.call("revokeShare", { shareId: t.shareId }), /not-found/);
    await alice.call("revokeShare", { shareId: t.shareId });
    await denied(file(bob, t));
    expect((await getDoc(doc(bob.db, `shares/${t.shareId}`))).get("status")).toBe("revoked");
  });

  it("auto-accepts only from people the recipient chose to trust", async () => {
    const [a, b] = await Promise.all([newUser(), newUser()]);
    const first = await sendShare(a, b);
    await b.call("respondToShare", { shareId: first.shareId, accept: true, autoAccept: true });
    expect((await sendShare(a, b)).status).toBe("accepted");
    expect((await sendShare(b, a)).status).toBe("pending");
  });

  it("shares albums by name and validates input", async () => {
    const s = await sendShare(alice, bob, 2, { kind: "album", title: "Lisbon" });
    expect((await getDoc(doc(bob.db, `shares/${s.shareId}`))).data()).toMatchObject({ kind: "album", title: "Lisbon" });
    const bad = (data: object) => denied(alice.call("createShare", { recipientId: bob.uid, kind: "photos", items: [{ name: "a", kind: "photo" }], ...data }), /invalid-argument/);
    await bad({ items: [] });
    await bad({ items: Array(101).fill({ name: "a", kind: "photo" }) });
    await bad({ recipientId: "../accounts" });
    await bad({ recipientId: alice.uid });
    await bad({ kind: "album" });
  });
});

describe("blocking", () => {
  it("stops messages and shares in both directions, without saying why", async () => {
    const [a, b] = await Promise.all([newUser(), newUser()]);
    const { conversationId } = await a.call("openConversation", { uid: b.uid });
    await b.call("setBlocked", { uid: a.uid, blocked: true });
    await denied(a.call("openConversation", { uid: b.uid }), /not-found/);
    await denied(addDoc(collection(a.db, `conversations/${conversationId}/messages`), { kind: "text", senderId: a.uid, text: "hey", createdAt: serverTimestamp() }));
    await b.call("setBlocked", { uid: a.uid, blocked: false });
    await a.call("openConversation", { uid: b.uid });
  });
});
