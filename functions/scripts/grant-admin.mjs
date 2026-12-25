// Makes the first administrator. Run from your own computer, never from the app:
//   gcloud auth application-default login
//   npm run grant-admin -- <project-id> <email> [admin|moderator]
import { applicationDefault, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore, FieldValue } from "firebase-admin/firestore";

const [projectId, email, role = "admin"] = process.argv.slice(2);
if (!projectId || !email || !["admin", "moderator"].includes(role)) {
  console.error("Usage: npm run grant-admin -- <project-id> <email> [admin|moderator]");
  process.exit(1);
}
const emulator = !!process.env.FIREBASE_AUTH_EMULATOR_HOST;
initializeApp(emulator ? { projectId } : { projectId, credential: applicationDefault() });
const user = await getAuth().getUserByEmail(email);
const account = getFirestore().doc(`accounts/${user.uid}`);
if (!(await account.get()).exists) {
  console.error("That person hasn't finished creating their profile in the app yet.");
  process.exit(1);
}
await account.update({ role });
await getAuth().setCustomUserClaims(user.uid, { role });
await getFirestore().collection("auditLogs").add({
  actorId: "grant-admin-script", action: "user.role", target: user.uid, detail: { role }, createdAt: FieldValue.serverTimestamp(),
});
console.log(`${email} is now ${role}. They need to sign out and in again.`);
