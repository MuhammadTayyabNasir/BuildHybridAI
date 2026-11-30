# Security policy

## Reporting a problem

Please do not open a public issue for security problems. Use GitHub's
[private vulnerability reporting](https://github.com/MuhammadTayyabNasir/BuildHybridAI/security/advisories/new)
for this repository. You can expect a reply within a few days.

## Supported versions

| Version | Supported |
|---|---|
| 1.0.x | Yes |
| < 1.0 | No |

## How PMA protects data

- Firebase App Check protects every Firebase AI Logic call.
- Firestore rules enforce roles: admins and managers manage the catalogue,
  settings and deletions; operators record readings and checks; viewers read.
- Cloud AI receives only counts and averages for dashboards and presentations,
  never operator names. When the cloud path is used, the assistant's text,
  Gemini Live audio and scanned paper-form pages are sent to Gemini through
  Firebase AI Logic (behind App Check).
- Offline sign-in keeps only a salted PBKDF2 hash (20,000 rounds), never the
  password or a fast unsalted hash.
- The "Try the demo" mode stays on the device and never uploads.

## Judge build (hackathon only)

The Android APK attached to the v1.0.x release for judges contains one App
Check **debug** token, so the app's AI features work on any phone without a
Play Store install. Anyone who unpacks the APK could read that token and pass
App Check. This is a deliberate, temporary trade-off allowed by the
#BuildHybridAI rules ("debug tokens are accepted in submissions"): the token
is registered only for this project, will be revoked in the Firebase console
after judging (Dec 2026), and production builds use Play Integrity / App
Attest instead. Firestore rules still validate every write regardless of App
Check.

## Secrets

Never commit service-account keys, App Check debug tokens or `.local/`. The
Firebase web/Android/iOS API keys in the repo are public client identifiers
restricted by App Check and Firestore rules.
