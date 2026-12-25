# Database and storage

"Function" means only Cloud Functions can write it. The rules themselves are in `firestore.rules` and `storage.rules`.

## Firestore

### `users/{uid}`: public profile
Read by any signed-in user. Listing is limited to 20 searchable profiles at a time.

| Field | Type | Written by |
| --- | --- | --- |
| `username` | string, lowercase, unique | Function |
| `displayName` | string, 1 to 40 | Owner |
| `avatarVersion` | integer, 0 = none | Owner |
| `searchable` | boolean | Owner; suspension turns it off |
| `createdAt` | timestamp | Function |

Subcollections, all private to the owner:

| Path | Fields | Written by |
| --- | --- | --- |
| `devices/{id}` | `token`, `platform`, `updatedAt` | Owner |
| `media/{sha256}` | `hash`, `size`, `name`, `contentType`, `kind`, `width`, `height`, `durationMs`, `takenAt` (ms), `uploadedAt` | Function |
| `blocks/{uid}` | `createdAt` | Function |
| `contacts/{uid}` | `autoAccept`, `createdAt` | Function; owner may delete |

### `usernames/{username}`
`uid`. Makes usernames unique. Function.

### `accounts/{uid}`: private account record
Read by the owner only.

| Field | Type | Written by |
| --- | --- | --- |
| `email` | string or null | Function |
| `status` | `active`, `suspended`, `deleting` | Function |
| `role` | null, `moderator`, `admin` | Function |
| `usedBytes`, `mediaCount`, `quotaBytes` | integer | Function |
| `backup` | `enabled`, `scope` (`selected` or `all`), `videos`, `wifiOnly`, `consentedAt` | Owner |
| `notifications` | `shares`, `messages` | Owner |
| `termsAcceptedAt`, `createdAt` | timestamp | Function |
| `lastActiveAt` | timestamp | Owner |

### `conversations/{uidA_uidB}`
The two user ids, sorted. Read by the two members.

| Field | Type | Written by |
| --- | --- | --- |
| `members` | two user ids | Function |
| `blockedBy` | user ids | Function |
| `unread` | map of user id to count | Function; a member may reset their own to 0 |
| `readAt`, `deliveredAt` | map of user id to timestamp | Each member, their own entry |
| `lastMessage` | `kind`, `senderId`, `at`, `text`, `count`, `albumTitle` | Function |
| `createdAt`, `updatedAt` | timestamp | Function |

`messages/{id}`: `kind` (`text` or `share`), `senderId`, `text`, `createdAt`. Share messages also have `shareId`, `count` and `albumTitle`, and only functions can create them. Text is limited to 1,000 characters.

### `shares/{shareId}`
Read by the sender, and by the recipient once sent. Moderators can read it only while `underReview` is true.

| Field | Type |
| --- | --- |
| `ownerId`, `recipientId`, `conversationId` | string |
| `kind` | `photos` or `album` |
| `title`, `note` | string or null |
| `itemCount`, `bytes` | integer |
| `status` | `uploading`, `pending`, `accepted`, `declined`, `revoked`, `removed` |
| `underReview` | boolean |
| `createdAt`, `respondedAt` | timestamp |

`items/{itemId}`: `name`, `kind`, `width`, `height`, `durationMs`, `takenAt`, `order`, `size`, `contentType`. The recipient can read these only after accepting. All written by functions.

### Operations

| Path | Contents | Read by |
| --- | --- | --- |
| `reports/{type_target_reporter}` | `targetType`, `targetId`, `reportedUid`, `reporterId`, `reason`, `details`, `status`, `resolution`, `resolvedBy`, `resolvedAt`, `note`, `createdAt` | Admins, moderators |
| `stats/daily/days/{yyyy-mm-dd}` | Daily totals: `signups`, `shares`, `itemsShared`, `messages`, `uploads`, `bytesUploaded`, `reports`, `deletions` | Admins, moderators |
| `auditLogs/{id}` | `actorId`, `action`, `target`, `detail`, `createdAt` | Admins |
| `rateLimits/{uid_action}` | `uid`, `start`, `count` | Nobody |
| `processedEvents/{id}` | `at`. Prevents double counting; deleted after 7 days | Nobody |

## Cloud Storage

| Path | Read | Write |
| --- | --- | --- |
| `avatars/{uid}/avatar.jpg` | Any signed-in user | Owner. JPEG under 1 MB |
| `users/{uid}/media/{sha256}/original` | Owner | Owner, once, while backup is on and within quota. Under 2 GB |
| `users/{uid}/media/{sha256}/thumb` | Owner | Same. JPEG under 1 MB |
| `shares/{ownerId}/{shareId}/{itemId}/original` | Sender; recipient after accepting; moderators while reported | Sender, only while the share is `uploading`. Under 500 MB |
| `shares/{ownerId}/{shareId}/{itemId}/thumb` | Same | Same. JPEG under 1 MB |

Backed-up and shared files are deleted only through functions.

## Functions

| Name | Who can call it |
| --- | --- |
| `completeProfile`, `deleteAccount` | Any signed-in user |
| `changeUsername`, `openConversation`, `setBlocked`, `createShare`, `finalizeShare`, `respondToShare`, `revokeShare`, `deleteCloudMedia`, `reportContent` | Active accounts |
| `adminOverview`, `adminListUsers`, `adminSetUserStatus`, `adminResolveReport` | Admins, moderators |
| `adminSetUserRole`, `adminSetQuota`, `adminDeleteUser` | Admins |
| `onMessageCreated`, `onBackupUploaded`, `nightlyCleanup` | Nobody; triggered by Firebase |

## On the phone (SQLite, `tessera.db`)

`favorites`, `albums`, `album_items`, `creations` and `backup_ledger`. They hold the system's identifiers for photos, never the photos.
