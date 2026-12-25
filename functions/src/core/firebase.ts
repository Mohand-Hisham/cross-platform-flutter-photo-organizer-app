import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { getStorage } from "firebase-admin/storage";
import { defineBoolean, defineInt } from "firebase-functions/params";
import { setGlobalOptions } from "firebase-functions/v2";

initializeApp();
export const db = getFirestore();
db.settings({ ignoreUndefinedProperties: true });
export const auth = getAuth();
export const messaging = () => getMessaging();
export const bucket = () => getStorage().bucket();

/** Turn on once App Check is registered for both apps (see docs/SETUP.md). */
export const enforceAppCheck = defineBoolean("ENFORCE_APP_CHECK", { default: false });
export const defaultQuotaGb = defineInt("DEFAULT_QUOTA_GB", { default: 5 });

setGlobalOptions({ region: "us-central1", maxInstances: 20, memory: "256MiB" });
export const callable = { enforceAppCheck, cors: true } as const;
