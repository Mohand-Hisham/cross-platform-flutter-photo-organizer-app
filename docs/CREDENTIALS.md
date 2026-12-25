# Accounts and keys

Nothing here is included in the project. You create each one, and only you hold it. No key is needed to try the app with the local emulators.

## Accounts

| Account | Cost | Needed for |
| --- | --- | --- |
| [Firebase / Google Cloud](https://console.firebase.google.com) with the **Blaze** plan | Pay for what you use, with a free allowance. Needs a payment card | Accounts, backup, sharing, admin site |
| [Google Play Console](https://play.google.com/console/signup) | One-time registration fee | Publishing on Android |
| [Apple Developer Program](https://developer.apple.com/programs/enroll/) | Yearly fee | TestFlight, App Store and ad hoc installs, push notifications, Sign in with Apple |
| [GitHub](https://github.com) | Free tier available; cloud Mac minutes count for more in private repositories | Hosting the code and cloud builds |
| [Codemagic](https://codemagic.io) | Free tier available | The easiest iPhone builds without a Mac |

## Keys and files

| Item | Where you get it | Where it goes | Secret? |
| --- | --- | --- | --- |
| Firebase app values | Firebase console > Project settings > Your apps | `config/firebase.json`, copied from `config/firebase.example.json`; CI secret `FIREBASE_CONFIG_JSON` | No, but don't commit it |
| `google-services.json` | Same page, Android app | `android/app/`; CI secret `GOOGLE_SERVICES_JSON` | No, but don't commit it |
| Google "Web client ID" | Firebase console > Authentication > Sign-in method > Google | `GOOGLE_SERVER_CLIENT_ID` in `config/firebase.json` | No |
| Android upload key (`.jks`) and passwords | You make it with `keytool` ([PUBLISHING.md](PUBLISHING.md)) | `android/key.properties`; CI secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | **Yes. Back it up** |
| SHA-1 and SHA-256 fingerprints | `keytool`, and Play Console > App signing | Firebase console > Project settings > Android app | No |
| APNs key (`.p8`) | Apple Developer > Keys, with Apple Push Notifications service on | Firebase console > Project settings > Cloud Messaging | **Yes** |
| Sign in with Apple key (`.p8`), Key ID, Team ID, Services ID | Apple Developer > Keys and Identifiers | Firebase console > Authentication > Apple | **Yes** |
| App Store Connect API key (`.p8`), Key ID, Issuer ID | App Store Connect > Users and Access > Integrations | Codemagic; or CI secrets `ASC_KEY_P8_BASE64`, `ASC_KEY_ID`, `ASC_ISSUER_ID` | **Yes** |
| iOS certificate (`.p12`) and profile | Codemagic makes them for you; or by hand ([PUBLISHING.md](PUBLISHING.md)) | GitHub only: `IOS_CERTIFICATE_P12_BASE64`, `IOS_CERTIFICATE_PASSWORD`, `IOS_PROFILE_BASE64` | **Yes** |
| Your Google sign-in on your computer | `gcloud auth application-default login` | Nowhere. Used once to appoint the first admin | **Yes** |

GitHub secrets: repository > Settings > Secrets and variables > Actions > New repository secret.

To turn a file into text for a `_BASE64` secret:

```bash
base64 -w0 file.p8                                                  # Linux
[Convert]::ToBase64String([IO.File]::ReadAllBytes("C:\full\path\file.p8"))   # Windows PowerShell
```

## Rules

- **Never put a service account key in the app, in `config/`, or in the repository.** The project doesn't need one anywhere.
- Firebase app values such as the API key identify the project. They are visible inside any published app and are safe there: the security rules decide who can do what.
- If a secret key leaks, revoke it where you made it, then replace it.
