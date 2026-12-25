# Security and privacy

## Who can see what

| | Owner | Recipient | Other users | Moderator | Admin | Firebase project owner |
| --- | --- | --- | --- | --- | --- | --- |
| Photos on the phone | Yes | No | No | No | No | No |
| Cloud backup | Yes | No | No | No | No | **Technically yes** |
| Shared photos | Yes | After accepting | No | Only while reported | Only while reported | **Technically yes** |
| Conversations | Yes | Yes | No | No | No | **Technically yes** |
| Email, usage, account status | Yes | No | No | Yes | Yes | Yes |
| Username, name, picture | Yes | Yes | Yes | Yes | Yes | Yes |

### The last column

Being an admin of the *app* gives no access to private photos or chats. The rules contain no exception for it, and tests check that an admin is refused.

Owning the *Firebase project* is different. Files are encrypted by Google in transit and at rest, but not end to end, so anyone with owner-level access to the Google Cloud project can open stored files in the console, bypassing the app's rules. As the project owner, that includes you. No setting in the app can prevent it. Say so honestly in your privacy policy, and reduce the risk:

- Keep the number of people with the Owner, Editor, Firebase Admin or Storage roles as small as possible. Review it in [Google Cloud console > IAM](https://console.cloud.google.com/iam-admin/iam).
- Give helpers the admin or moderator role in the app, never a role in the project.
- Turn on **Data Access audit logs** for Cloud Storage and Firestore (IAM & Admin > Audit Logs), so any direct access leaves a record. Logs can add cost.
- Use two-step verification on every account with project access.
- Don't create service account keys. Nothing in this project needs one.

True end-to-end encryption would close this gap, but it would also mean lost passwords lose photos, and no moderation. It would be a separate project.

## Protections in place

- **Default deny.** Any path the rules don't mention is refused.
- **Consent.** The storage rules refuse backup uploads unless the account has backup turned on, so even a faulty app can't upload a gallery silently.
- **Sharing.** Recipients can't see items before accepting. Declining or taking back a share deletes its files. Someone who already saved a photo keeps their copy.
- **Links.** The app never creates public links to photos.
- **Location.** Photos sent at the standard quality are re-encoded without metadata, which removes GPS position. Originals keep it.
- **Roles.** Set only by the grant script or another admin. Staff functions check the stored role as well as the sign-in token, so a demotion takes effect immediately.
- **Suspension** blocks new sign-ins, ends sessions and stops writes at once. A session already open can still read its own data for up to an hour.
- **Abuse limits** on sharing, reporting, opening conversations and changing usernames.
- **Audit log.** Every staff action is recorded and can't be edited from the app.
- **On the phone.** System backup is off for the app's data. Downloaded private files are cached and wiped at sign-out.

## Handling reports

Reporting a share lets moderators see that share, and the app tells the reporter so. Resolving the report ends the access.

**Reports with the reason "minor safety" need special care.** Removing content or suspending the user deletes the reported files, which may be evidence. Before resolving such a report:

1. Don't download, copy or forward the material.
2. Follow the reporting law where you operate. In the United States, providers must report apparent child sexual abuse material to [NCMEC's CyberTipline](https://report.cybertip.org) and preserve it for the required period. Other countries have their own hotlines, listed by [INHOPE](https://www.inhope.org).
3. Get legal advice before launch on what you must preserve and for how long.

## Known gaps

- Text notes and photos are not scanned automatically. Moderation relies on reports.
- App Check is off until you enable it ([SETUP.md](SETUP.md)).
- There is no automated export of someone's data. If a person asks for one, they can download their backup in the app; the rest has to be prepared by hand.
- The rules and functions have automated tests, but no outside security review has been done. Consider one before a large launch.

## Reporting a vulnerability

Publish a contact address, such as your `SUPPORT_EMAIL`, and answer promptly.
