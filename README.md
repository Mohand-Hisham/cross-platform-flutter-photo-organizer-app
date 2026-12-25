# Tessera

A private photo organizer, editor and sharing app for Android and iPhone, built with Flutter and Firebase.

> **Before you publish:** "Tessera" and the app id `app.tessera.photos` are working names. Check that the name isn't trademarked in your market and is free on both stores. The app id can never change after the first upload.

## What it does

| Area | Included |
| --- | --- |
| Gallery | Photos and videos by date, three grid densities, date scrubber, device albums, search by date, type and file name, favourites, custom albums, details, delete |
| Permission | Explained before the system asks. Full, selected-photos, denied and permanently denied access are all handled |
| Editor | Crop, straighten, rotate, flip, eight adjustments, nine filters, blur and focus blur, before/after. Always saves a new image |
| Collage | 2 to 9 photos, 38 layouts, five shapes, pan and zoom per photo, spacing, border, corners, backgrounds, export up to 4096 px |
| Sharing | Find people by username, send photos or an album, accept or decline, take a share back, block, report |
| Messages | One-to-one chats around photos, with short notes, delivery and read status, push notifications |
| Backup | Off until turned on. Original quality, no duplicates, delete and download from any signed-in device |
| Admin site | Users, suspension, usage totals, reports. No access to private photos or chats |

Everything on the device works without an account. An account is only needed for backup and sharing.

## Limits worth knowing

- Backups and uploads run while the app is open. An upload cut off by closing the app starts again next time.
- Favourites and custom albums stay on the phone. They are not synchronized.
- A shared album is a copy made at that moment. Photos added later are not sent.
- Edited photos are exported at up to 24 megapixels. Larger originals are scaled down in the edited copy.
- Search uses dates, types and file names. It does not recognize what is in a photo.
- Stored photos are protected by access rules, not end-to-end encrypted. [docs/SECURITY.md](docs/SECURITY.md) says what that means.

## Try it now, without a Firebase account

You need [Flutter 3.50.4 or later](https://docs.flutter.dev/get-started/install), [Node.js 22](https://nodejs.org), [Java 25](https://adoptium.net) and an Android phone with [USB debugging](https://developer.android.com/studio/debug/dev-options) on.

1. Start the local backend and leave it running:

   ```bash
   npm install -g firebase-tools
   npm --prefix functions install
   npm --prefix functions run build
   firebase emulators:start --project demo-tessera
   ```

2. In a second terminal, connect the phone by USB and let it reach your computer:

   ```bash
   for p in 9099 5001 8080 9199; do adb reverse tcp:$p tcp:$p; done
   flutter run --dart-define=USE_EMULATORS=true --dart-define=EMULATOR_HOST=127.0.0.1
   ```

   On Windows PowerShell, run `adb reverse` once for each port instead of the loop.
   In an Android Studio virtual device, skip `adb reverse` and use `flutter run --dart-define-from-file=config/emulators.json`.

3. Create two accounts with made-up emails and send photos between them. The data disappears when you stop the emulators. Google and Apple sign-in and push notifications need a real project.

## Set it up for real

Follow these in order:

1. [docs/CREDENTIALS.md](docs/CREDENTIALS.md): every account and key you need, and where it goes
2. [docs/SETUP.md](docs/SETUP.md): connect Firebase and deploy the backend
3. [docs/PUBLISHING.md](docs/PUBLISHING.md): build for both stores, with no Mac

## Build

```bash
flutter build apk --release --dart-define-from-file=config/firebase.json        # to install and test
flutter build appbundle --release --dart-define-from-file=config/firebase.json  # for Google Play
flutter build web --release -t lib/main_admin.dart --dart-define-from-file=config/firebase.json  # admin site
firebase deploy --only hosting --project YOUR_PROJECT_ID                        # publish the admin site
```

Leave out `--dart-define-from-file` to build without Firebase. iPhone builds run in the cloud: `.github/workflows/ios-release.yml` or `codemagic.yaml`. You can put the app on your own iPhone [for free, with no Mac](docs/IPHONE_FREE.md).

## Test

```bash
flutter analyze
flutter test
firebase emulators:exec --project demo-tessera "npm --prefix functions test"   # rules and functions
```

## Where things are

```
lib/
  main.dart, main_admin.dart   the app and the admin site
  app/                         start-up, routing, build-time settings
  core/                        design system, local database, Firebase access, helpers
  features/<name>/             domain (rules and data), data (platform and Firebase), presentation (screens)
functions/                     Cloud Functions, their tests, and the first-admin script
firestore.rules, storage.rules who may read and write what
android/, ios/                 native projects
config/                        settings templates (real values are never committed)
tool/icons/generate.py         redraws every app icon
docs/                          set-up, publishing, architecture, security, policy templates
```

More: [architecture](docs/ARCHITECTURE.md), [database](docs/DATABASE.md), [security](docs/SECURITY.md), [privacy policy template](docs/PRIVACY_POLICY.md), [terms template](docs/TERMS.md).
