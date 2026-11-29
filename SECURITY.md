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
  never operator names.
- Offline sign-in keeps a salted PBKDF2 hash, not the password.
- The "Try the demo" mode stays on the device and never uploads.

## Secrets

Never commit service-account keys, App Check debug tokens or `.local/`. The
Firebase web/Android/iOS API keys in the repo are public client identifiers
restricted by App Check and Firestore rules.
