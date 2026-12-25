# Architecture

## Shape

```
 Android / iOS app                        Admin site (Flutter web)
   on-device: gallery, editor, collage      users, reports, totals
            |                                        |
            |  Firebase SDKs, as the signed-in user  |
            v                                        v
   Authentication · Firestore · Storage  <- security rules decide every request
            |                                        |
            +-------------> Cloud Functions <--------+
                 anything that involves another person,
                 a role, a quota or a deletion
```

The app and the admin site are two entry points of one codebase (`lib/main.dart`, `lib/main_admin.dart`). Admin code is never compiled into the phone app.

## Layers

Each folder in `lib/features/` has up to three parts:

- **domain**: plain Dart. Rules, data types and interfaces, with no Firebase or platform calls. This is where most unit tests are.
- **data**: implementations over PhotoKit/MediaStore, SQLite and Firebase.
- **presentation**: screens and Riverpod providers.

Dependencies point inwards. Screens use interfaces such as `GalleryRepository`; the real ones are supplied at start-up, and tests supply fakes.

## Decisions

| Decision | Why |
| --- | --- |
| No account needed for on-device features | People can try the app first, and App Store rule 5.1.1(v) expects it |
| Sharing goes through functions, not direct writes | One place checks blocks, suspension, limits and that every file arrived |
| Shares are copies in their own folder | Taking a share back or removing it never touches the sender's originals, and recipients never gain access to the backup folder |
| Backups are named by SHA-256 of the file | The same photo is stored once, even from two phones, and an interrupted run can't create duplicates |
| No download URLs | They contain a permanent token that would outlive a revoked share. Files are read through the signed-in user's permission |
| Editing is a recipe, replayed on export | Undo is instant, the original is untouched, and preview and export use the same numbers |
| Timeline row heights are computed up front | Scrolling, the date scrubber and drag-select work without building off-screen tiles |
| Counters are updated by functions from Storage's own sizes | A modified app can't lie about its usage |

## Main flows

**Sending.** `createShare` authorizes and reserves upload slots → the app uploads a preview and a file for each item → `finalizeShare` checks every file, sets the share to pending (or accepted, if the recipient trusts the sender) and adds a message → `onMessageCreated` updates the conversation and sends a push → `respondToShare` opens the files to the recipient, or deletes them. Shares never finished are removed the next night.

**Backup.** The person turns it on → each file is hashed → known hashes are skipped → the rest are uploaded to a folder only they can read → `onBackupUploaded` records it and updates their usage. The storage rules refuse uploads while backup is off or the quota is full.

**Reporting.** The recipient reports a share → that share alone becomes readable by moderators → resolving the report closes that access again.

**Deleting an account.** A sign-in within the last ten minutes is required → files, shares in both directions, conversations, profile, username and sign-in are erased.

## Offline

The gallery, editor and collage work offline. Firestore keeps recently seen conversations on the device and sends text notes when the connection returns. Sending photos and accepting shares need a connection.

## Regions and scale

Functions run in `us-central1` with at most 20 instances each. Raise `maxInstances` in `functions/src/core/firebase.ts` as usage grows.
