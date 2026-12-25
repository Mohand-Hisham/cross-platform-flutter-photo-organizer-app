# Put the app on your iPhone for free

No Mac and no paid Apple account. You need a Windows PC, a USB cable, an iPhone on iOS 15 or later, and an ordinary Apple ID.

A cloud Mac builds the app without a signature. A free Windows program then signs it with your Apple ID and installs it.

## 1. Build it on Codemagic

1. Sign in at [codemagic.io](https://codemagic.io) with GitHub. Use your **personal account**, not a team: only personal accounts get the free Mac minutes (500 a month).
2. **Add application** > choose this repository > project type **Flutter**. If it offers a workflow editor, switch to **codemagic.yaml**.
3. **Start new build** > branch `main` > workflow **iPhone test app (free, no Apple account)**.
4. When it finishes, download **Tessera-unsigned.ipa** from the artifacts.

GitHub can build the same file: Actions > **iOS release** > Run workflow. The file is under Artifacts, inside a zip.

## 2. Install it with Sideloadly

1. On the PC, install [Sideloadly](https://sideloadly.io). Its site links the versions of iTunes and iCloud it needs; the Microsoft Store versions don't work.
2. Connect the iPhone by USB, unlock it and tap **Trust**.
3. Drag `Tessera-unsigned.ipa` into Sideloadly, enter your Apple ID and press **Start**. Sideloadly is made by a third party, not Apple, and it signs in to Apple as you, so use a second Apple ID made just for this.
4. On the iPhone, open Settings > General > **VPN & Device Management**, tap the Apple ID and choose **Trust**.
5. On iOS 16 or later, turn on Settings > Privacy & Security > **Developer Mode**. The phone restarts.

## What the free way can't do

These are Apple's limits:

- **The app stops opening after 7 days.** Install the same file again with the same Apple ID, without deleting the app first, and your albums and favourites stay.
- **It only works on phones you connect yourself**, with up to three such apps at a time. You can't send it to other people.
- **No push notifications and no Sign in with Apple.** This build hides both. Email sign-in works once Firebase is connected; Google sign-in may not, because Sideloadly can change the app id.
- **No App Store or TestFlight.** Those need the paid Apple Developer Program, and so do ad hoc installs. When you're ready, follow [PUBLISHING.md](PUBLISHING.md).

## Backup and sharing

The free build has no Firebase project, so only the on-device features work. To add one, follow [SETUP.md](SETUP.md), create a variable group named `tessera` in Codemagic with `FIREBASE_CONFIG_JSON`, and add this to the `ios-free` workflow in `codemagic.yaml`, under `environment:`

```yaml
      groups:
        - tessera
```
