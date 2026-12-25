# Publish to both stores, without a Mac

Do [SETUP.md](SETUP.md) first. Store rules change: where a step has a link, check the current wording. Facts here were checked in December 2026.

## Before either store

- [ ] Check that you may use the name and app id. The app id is permanent.
- [ ] Publish your privacy policy and terms at public web addresses. Start from [PRIVACY_POLICY.md](PRIVACY_POLICY.md) and [TERMS.md](TERMS.md).
- [ ] Publish a page that explains how to ask for account deletion without the app. Google Play asks for its address.
- [ ] Make a **test account for reviewers** with a few sample photos, plus a second account so there is a conversation and a pending share to look at.
- [ ] Take screenshots on a phone. The store icon and feature graphic are in `docs/store/`.
- [ ] Decide who answers reports. Both stores expect you to act on them quickly.

---

## Android

### 1. Make your upload key, once

```bash
keytool -genkeypair -v -keystore tessera-upload.jks -alias upload -keyalg RSA -keysize 4096 -validity 10000
```

Run it in the project folder. Keep the file and its passwords somewhere safe outside the project too. Then copy `android/key.properties.example` to `android/key.properties` and fill it in. Neither file is committed.

### 2. Build

On your computer:

```bash
flutter build appbundle --release --dart-define-from-file=config/firebase.json
```

The result is `build/app/outputs/bundle/release/app-release.aab`. If you see a warning about the debug key, `key.properties` wasn't found and Play will refuse the file.

Or in the cloud: add the Android secrets from [CREDENTIALS.md](CREDENTIALS.md), then GitHub > Actions > **Android release** > Run workflow, and download the result from the finished run.

Raise the number after `+` in `version:` in `pubspec.yaml` for every upload. The cloud builds do this for you.

### 3. Create the app in Play Console

1. Create app, then follow the dashboard's checklist.
2. Upload the `.aab` to **Internal testing** first and install it from the link.
3. Open **App signing** and copy the SHA-1 and SHA-256 of the **app signing key** into Firebase (Project settings > Android app). Google re-signs your app with this key. **Without this step, Google sign-in works in your tests but fails for everyone who installs from Play.**

### 4. Photo and video permission declaration

Under Policy > App content. Tessera asks for broad access, which Google allows only for apps whose core purpose needs it, and only with a declaration ([policy](https://support.google.com/googleplay/android-developer/answer/14115180)). Choose the gallery / photo management use and explain why the system photo picker isn't enough. For example:

> Tessera is a gallery app. Its main screen shows the user's whole photo and video library by date and by album, with search, favourites, custom albums and deletion. The Android photo picker returns only items chosen one at a time and can't display or organize a library. The app explains the access before asking, works with "Select photos", and uploads nothing unless the user turns on backup or sends an item.

Google may ask for a short video showing the explanation screen, the permission dialog and the gallery.

### 5. Data safety form

Check these against how you run the app:

| Question | Answer |
| --- | --- |
| Collects or shares required data types? | Yes |
| Encrypted in transit? | Yes |
| Can users request deletion? | Yes: in the app, and at your web page |
| Personal info: name, email, user IDs | Collected. App functionality, account management. Optional, because the app works without an account |
| Photos and videos | Collected, optional. App functionality |
| Messages: other in-app messages | Collected, optional. App functionality |
| Files and docs, contacts, precise location | Not collected as separate data. Original photos can contain a location: mention this in the privacy policy |
| App activity: app interactions | Collected (last active time). App functionality |
| Device or other IDs | Collected (notification token). App functionality |
| Shared with third parties? | No. Google Firebase acts as your service provider, and sending to a person you choose is a user-initiated transfer |

Also complete the content rating (say that users can share content and communicate), target audience (not children), ads (none) and app access (give the test account).

### 6. Closed test for new personal accounts

If your developer account is **personal** and was created after 13 November 2023, you must run a closed test with at least **12 testers opted in for 14 days in a row** before you can apply for production ([details](https://support.google.com/googleplay/android-developer/answer/14151465)). Start early and invite more than 12, because people drop out. Organization accounts are exempt.

### 7. Release

Promote the build to production and start with a small percentage of users.

Play currently requires new apps and updates to target Android 16 (API 36) ([details](https://support.google.com/googleplay/android-developer/answer/11926878)). This project does, through Flutter. Update Flutter about once a year to keep up.

---

## iPhone

The App Store and TestFlight need the paid Apple Developer Program. Everything below runs in a browser. To try the app on your own iPhone first, for free, see [IPHONE_FREE.md](IPHONE_FREE.md).

### 1. Create the app record

1. Finish step 7 of [SETUP.md](SETUP.md), so the App ID has Push Notifications and Sign in with Apple. Signing fails without both.
2. In [App Store Connect](https://appstoreconnect.apple.com) > Apps > + > New App: platform iOS, bundle ID `app.tessera.photos`, any SKU.
3. Users and Access > Integrations > App Store Connect API > create a key with the **App Manager** role. Download the `.p8` (one chance) and note the Key ID and Issuer ID.

### 2. Route A: Codemagic (recommended)

Codemagic creates and stores the certificate and profile for you.

1. Put the project on GitHub and sign in to [codemagic.io](https://codemagic.io) with it. Add the repository. It finds `codemagic.yaml`.
2. Team settings > Integrations > Developer Portal: add the API key and name it exactly `tessera_asc`.
3. Team settings > Code signing identities: generate an **Apple Distribution** certificate, then fetch the **App Store** profile for `app.tessera.photos`. If none exists, create it at developer.apple.com > Profiles > App Store Connect, choosing that certificate.
4. In the app's environment variables, create a group named `tessera` with `FIREBASE_CONFIG_JSON` set to the whole contents of `config/firebase.json`, marked secret.
5. Start the workflow **iOS to TestFlight**. The build appears in App Store Connect > TestFlight after Apple has processed it.

For Android on Codemagic, upload your keystore under Code signing identities with the reference name `tessera_upload`.

### 3. Route B: GitHub Actions

Run **iOS release** with no secrets first. It gives you an unsigned file, which shows that everything builds. It can't go on the App Store, but you can install it on your own iPhone ([IPHONE_FREE.md](IPHONE_FREE.md)).

To sign, make a certificate on Windows or Linux with OpenSSL (Git for Windows includes it):

```bash
openssl genrsa -out ios.key 2048
openssl req -new -key ios.key -out ios.csr -subj "/emailAddress=you@example.com/CN=Tessera Distribution/C=US"
```

1. developer.apple.com > Certificates > + > **Apple Distribution** > upload `ios.csr` > download `distribution.cer`.
2. Turn it into a `.p12`. Choose a password when asked:

   ```bash
   openssl x509 -in distribution.cer -inform DER -out ios.pem -outform PEM
   openssl pkcs12 -export -legacy -inkey ios.key -in ios.pem -out ios.p12
   ```

   If `-legacy` isn't recognized, leave it out.
3. Profiles > + > **App Store Connect** > `app.tessera.photos` > that certificate > download.
4. Add the iOS secrets from [CREDENTIALS.md](CREDENTIALS.md).
5. Run **iOS release** again, with "Upload to TestFlight" ticked if you added the App Store Connect key.

Certificates and profiles last a year.

### 4. Test

Install **TestFlight** on an iPhone and add yourself as an internal tester. Test on a real device before submitting: photo access (all, selected, none), Google and Apple sign-in, a push notification with the app closed, saving an edit, backup, and account deletion.

This matters more than usual: the iPhone version can't be run on the computer used for development, so TestFlight is where problems will show.

### 5. App Store listing

**App privacy.** Declare these as linked to the user, not used for tracking, for app functionality: email address, name, user ID, photos or videos, emails or text messages (the notes), other user content, device ID, product interaction. This matches `ios/Runner/PrivacyInfo.xcprivacy`.

**Rules reviewers check for an app like this:**

| Rule | What the app has | What you must do |
| --- | --- | --- |
| [1.2 User-generated content](https://developer.apple.com/app-store/review/guidelines/#user-generated-content) | Terms at sign-up, reporting, blocking, suspension, admin review | Publish a contact address and act on reports promptly |
| 4.8 Login services | Sign in with Apple next to Google | Finish the Apple setup |
| 5.1.1(v) Account deletion | In the app, with Apple token removal | Nothing |
| 5.1.1 Permissions | Explanation first, works with limited access | Nothing |

**Review notes.** Give both test accounts and say how to reach the shared photos, reporting, blocking and account deletion. Mention that the app works without an account.

**Encryption.** Already answered in the project: only standard encryption (HTTPS).

Apple requires uploads to be built with Xcode 26 or later ([requirements](https://developer.apple.com/news/upcoming-requirements/)). Both cloud routes use it.

---

## After launch

- Look at the admin site every day for reports. Read [SECURITY.md](SECURITY.md) before handling anything involving a minor.
- Watch Firebase usage and your budget alerts for the first weeks.
- Turn on App Check (SETUP.md, step 10).
- Keep every `.aab` and its `mapping.txt`, which decodes crash reports.
