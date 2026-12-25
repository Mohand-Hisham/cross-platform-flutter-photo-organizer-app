# Connect Firebase

Allow about an hour. You need a computer with Flutter, Node.js 22 and the project folder. Replace `YOUR_PROJECT_ID` throughout.

## 1. Create the project

1. Open the [Firebase console](https://console.firebase.google.com) and choose **Create a project**. Note the project ID it shows.
2. Upgrade it to the **Blaze** plan (bottom of the left menu). Cloud Functions and Cloud Storage both require it. There is a monthly free allowance; beyond that Google charges your card for what people store, download and use.
3. Set a budget alert now: [Google Cloud console > Billing > Budgets & alerts](https://console.cloud.google.com/billing/budgets). An alert emails you. It does not stop charges.

## 2. Turn on the services

In the left menu, under Build:

1. **Authentication** > Get started > enable **Email/Password** and **Google**. Leave Apple for step 7.
2. **Firestore Database** > Create database > location **nam5 (United States)** > production mode.
3. **Storage** > Get started > location **US-CENTRAL1** > production mode.

Locations can't be changed later. The functions run in `us-central1`, and the backup function must be in a region that matches the storage bucket. To host elsewhere, choose the other region for both databases and change `us-central1` in `functions/src/core/firebase.ts` and `lib/app/config.dart` before deploying.

## 3. Register the apps

In Project settings > Your apps, add three apps:

| App | Identifier | Afterwards |
| --- | --- | --- |
| Android | `app.tessera.photos` | Download `google-services.json` to `android/app/` |
| Apple | `app.tessera.photos` | Download `GoogleService-Info.plist` and keep it open; it isn't added to the project |
| Web | Any nickname, for the admin site | Keep the page with the values open |

If you change the app id here, also change it in `android/app/build.gradle.kts`, `ios/Runner.xcodeproj/project.pbxproj`, `codemagic.yaml` and `.github/workflows/ios-release.yml`.

## 4. Fill in config/firebase.json

Copy `config/firebase.example.json` to `config/firebase.json` and fill it in:

| Key | Where to find it |
| --- | --- |
| `FIREBASE_PROJECT_ID`, `FIREBASE_STORAGE_BUCKET`, `FIREBASE_SENDER_ID` | Web app values: `projectId`, `storageBucket`, `messagingSenderId` |
| `FIREBASE_WEB_API_KEY`, `FIREBASE_WEB_APP_ID` | Web app values: `apiKey`, `appId` |
| `FIREBASE_ANDROID_API_KEY`, `FIREBASE_ANDROID_APP_ID` | `google-services.json`: `current_key`, `mobilesdk_app_id` |
| `FIREBASE_IOS_API_KEY`, `FIREBASE_IOS_APP_ID`, `FIREBASE_IOS_CLIENT_ID` | `GoogleService-Info.plist`: `API_KEY`, `GOOGLE_APP_ID`, `CLIENT_ID` |
| `GOOGLE_SERVER_CLIENT_ID` | Authentication > Sign-in method > Google > Web SDK configuration > Web client ID |
| `SUPPORT_EMAIL` | The address people should write to |

If `CLIENT_ID` is missing from the plist, enable Google sign-in first and download the file again.

**Alternative:** [`flutterfire configure`](https://firebase.google.com/docs/flutter/setup) writes the Firebase values into `lib/firebase_options.dart` instead. You still need `config/firebase.json` for `GOOGLE_SERVER_CLIENT_ID` and `FIREBASE_IOS_CLIENT_ID`. This project already applies the google-services plugin, so afterwards check `git diff android/` and undo any second copy of that plugin line.

## 5. Add the Android fingerprints

Google sign-in on Android fails without these. For test builds on your computer:

```bash
keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android
```

On Windows the file is `%USERPROFILE%\.android\debug.keystore`. Copy the **SHA-1** and **SHA-256** lines into Project settings > Your apps > Android > Add fingerprint. Do the same later for your upload key and for the Play signing key ([PUBLISHING.md](PUBLISHING.md)).

## 6. Deploy the backend

```bash
npm install -g firebase-tools
firebase login
npm --prefix functions install
cp functions/.env.example functions/.env.YOUR_PROJECT_ID
firebase deploy --only firestore,storage,functions --project YOUR_PROJECT_ID
```

- If it asks to let Storage rules read Firestore, answer **Yes**. Without that, uploads and shared photos are refused.
- The first deployment turns on several Google services and can fail with a permissions message. Wait five minutes and run it again.
- Indexes keep building for a few minutes after it finishes.

`DEFAULT_QUOTA_GB` in the `.env` file is the backup space each new account gets.

## 7. Push notifications and Apple sign-in

Requires the Apple Developer Program. At [developer.apple.com/account](https://developer.apple.com/account):

1. **Identifiers** > add an App ID for `app.tessera.photos` with **Push Notifications** and **Sign in with Apple** turned on.
2. **Keys** > add a key with **Apple Push Notifications service (APNs)**. Download the `.p8` (you only get one chance). In Firebase: Project settings > Cloud Messaging > Apple app > APNs Authentication Key > upload it with its Key ID and your Team ID.
3. **Keys** > add a key with **Sign in with Apple** for this App ID, and **Identifiers** > add a **Services ID**, for example `app.tessera.photos.signin`.
4. In Firebase: Authentication > Sign-in method > Apple > enable, then enter the Services ID, Team ID, Key ID and the key's contents. Copy the callback URL shown there into the Services ID's Sign in with Apple settings.

The key also lets the app withdraw Apple's sign-in token when someone deletes their account, which Apple requires. Android notifications need no extra steps.

## 8. Appoint the first administrator

There is no way to become an admin from inside the app. Create your account in the app first, including a username, then on your computer install the [gcloud CLI](https://cloud.google.com/sdk/docs/install) and run:

```bash
gcloud auth application-default login
npm --prefix functions run grant-admin -- YOUR_PROJECT_ID you@example.com
```

Sign out and in again. From then on you can appoint others in the admin site.

## 9. Publish the admin site

```bash
flutter build web --release -t lib/main_admin.dart --dart-define-from-file=config/firebase.json
firebase deploy --only hosting --project YOUR_PROJECT_ID
```

It opens at `https://YOUR_PROJECT_ID.web.app`. Anyone can load the sign-in page, but only admins and moderators get past it.

To show reported photos there, allow the site to read from storage. Put your project ID in `storage.cors.json`, then:

```bash
gcloud storage buckets update gs://YOUR_STORAGE_BUCKET --cors-file=storage.cors.json
```

`YOUR_STORAGE_BUCKET` is the `FIREBASE_STORAGE_BUCKET` value.

## 10. Later: App Check

App Check refuses requests that don't come from your real app. Turn it on once the app is on the stores, in this order:

1. Firebase console > App Check > register the Android app with **Play Integrity** and the Apple app with **DeviceCheck** (needs a DeviceCheck key from Apple Developer > Keys). Register the web app with reCAPTCHA if the admin site will be covered too.
2. Release a version built with `"APP_CHECK": true`.
3. Watch the App Check metrics until nearly all requests are verified.
4. Set `ENFORCE_APP_CHECK=true` in `functions/.env.YOUR_PROJECT_ID` and deploy the functions. Then enforce it for Firestore and Storage in the console.

Enforcing before people have updated locks them out. Enforcing it for functions also covers the admin site.

## Check that it works

1. Run the app with `flutter run --dart-define-from-file=config/firebase.json`.
2. Create two accounts and send a photo from one to the other.
3. Turn on backup in one, wait for a photo to finish, and see it in the Firebase console under Storage.

If something is refused, look at Firebase console > Functions > Logs first.
