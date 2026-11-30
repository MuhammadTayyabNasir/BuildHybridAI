# Changelog

All notable changes to PMA are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/spec/v2.0.0.html): MAJOR for
incompatible data or API changes, MINOR for new features, PATCH for fixes.
The app version lives in `flutter_app/pubspec.yaml` (`version: x.y.z+build`);
each release is tagged `vX.Y.Z`.

## [Unreleased]

## [1.0.1] - 2026-11-29

### Fixed
- CodeRabbit review (17 findings): operator undo vs. delete rules, admin
  account creation, Live corrections and early confirmations, one shared AI
  channel for Nano status, overnight readings in "today" counts, failed saves
  stay retryable (batches resume without duplicates), OCR ditto marks never
  replace numeric moisture, partly invalid date codes rejected, demo cleanup
  removes sample readings, seeding and clearing cannot overlap, reading
  deletions go to the right collection, screen-reader tab actions, iPad share
  anchor, slide numbers must match computed values.

### Security
- Manager push alerts go only to phones of users whose stored role is admin or
  manager (checked by the Cloud Function), instead of an FCM topic any client
  could join. Failed pushes retry only for phones still pending (batches of 500); Node.js 22 runtime.
- Numbers are parsed as finite only (`NaN`, `Infinity` rejected) and the
  Firestore rules validate types and ranges server-side, so a tampered web
  client cannot write impossible values.

### Added
- Paper forms: rows written one column right of the printed headings are moved
  back (checked on two real scanned sheets with Firebase AI Logic).
- Architecture diagrams (`docs/diagrams/`), demo video guide
  (`docs/VIDEO_GUIDE.md`), Devpost thumbnail and title card.
- Boundary-value tests and 11 Firestore emulator tamper tests (run in CI).
- Testing report (`docs/TESTING.md`), UI hand-off folder, hosted web demo
  and release APKs.


## [1.0.0] - 2026-11-29

First public release, built for the #BuildHybridAI 2026 hackathon on top of
the author's earlier packing-monitor app (baseline commit `133150f`).

### Added
- Hybrid AI with Firebase AI Logic: Gemini Nano 4 on-device
  (`OnDeviceModelOption.PREVIEW`) on Android, Chrome's built-in model on web,
  cloud Gemini (`gemini-3.8-flash`, automatic switch to `gemini-3.5-flash-lite`
  when overloaded) and an offline Urdu / Roman Urdu / English rules parser.
  Every answer shows its engine.
- Voice assistant "Dabba": readings, packing checks, counts, missed entries,
  daily report, opening screens, general questions; read-back before saving,
  fast mode (default), batch dictation, undo and audit fields.
- Gemini Live voice conversation through one validated function tool.
- Insights: Gemini-built dashboards from name-free aggregates, read aloud.
- Weekly presentation: AI-written 7-slide review for any week, charts drawn
  by the app, narrated by Dabba in English or Urdu, exported as PowerPoint.
- Automations on the phone (shift-end checks, red-limit alerts, reminders),
  AI-suggested rules that need admin approval; Cloud Functions for manager push.
- Paper forms: photo (on-device OCR + Nano) and bulk PDF (cloud) extraction with
  ditto filling and a review grid.
- Animated login with account creation and "Try the demo" mode with sample data.
- Dabba guide: first-start tour, "explain this page" sheet / desktop side panel.
- Animated Today hero, 3D illustrations, PMA app icon, phone and desktop layouts
  (persistent sidebar, pages open next to it), Android, Chrome and iOS builds.
- CI (analyze, test, web and Android builds), contribution and security docs.

### Security
- Role-based Firestore rules (admins and managers manage catalogue and
  settings; operators record; viewers read).
- Offline sign-in stores a salted PBKDF2 hash instead of the password.
- App Check on every AI call.

[Unreleased]: https://github.com/MuhammadTayyabNasir/BuildHybridAI/compare/v1.0.1...HEAD
[1.0.1]: https://github.com/MuhammadTayyabNasir/BuildHybridAI/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/MuhammadTayyabNasir/BuildHybridAI/releases/tag/v1.0.0
