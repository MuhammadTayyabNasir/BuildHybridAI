# Testing and quality report (v1.0.x)

What was tested, how, and the results. Accuracy and safe saving come first;
speed second.

| Area | Method | Result |
|---|---|---|
| Unit logic (white-box) | `flutter test`, 116 tests in 15 files | **All pass** (locally and in CI) |
| Boundary values | Limits tested at, just inside and just outside | **All pass** (see below) |
| Tamper / security | Firestore rules in the emulator, 12 attack scenarios | **All pass**: tampered writes are rejected by the server |
| Code coverage | `flutter test --coverage` (lcov) | Core logic 82–96 %; see below |
| Static analysis | `flutter analyze` (flutter_lints) | **No issues** |
| AI code review | CodeRabbit CLI (17 findings), Codex reviews | All fixed and re-reviewed (see "Reviews") |
| Continuous integration | GitHub Actions on every push | Analyze, test, web build, Android build: **green** |
| Device tests (black-box) | Galaxy A12 (Android 13), release APK | Flows below pass |
| Web tests (black-box) | Chrome, phone (390×844) and desktop (1440×900) | Flows below pass |
| UI walk | Playwright screenshot walk of every screen | Screens in `docs/screenshots/` |
| Performance | adb on the A12, SurfaceFlinger frame timing, Lighthouse | Numbers below |

## White-box testing (unit tests)

Run with `cd flutter_app && flutter test` (CI runs the same).

| File | Tests | What it proves |
|---|---:|---|
| `assistant_test.dart` | 40 | Urdu / Roman Urdu / English parsing (number words, sections, shifts), read-back and save only after "haan", "nahi" cancels, "nahi 48 karo" corrects, fast mode saves only all-green readings (yellow/red still ask), fast mode on by default, batch dictation, undo, missed-entry schedule, daily summary wording from the model, general questions answered without saving, offline routing skips the model, voice packing checks, input limits (humidity 0/100/101, temperature 70/71, batch of 20), failed saves stay retryable and a failed batch resumes without duplicates |
| `automations_test.dart` | 12 | Rule engine: reminders, shift-end missed-reading checks, red-limit alerts, de-duplication, AI-suggested rules stay paused until approved |
| `extraction_test.dart` | 16 | Column-shift repair on rows copied from a real scanned sheet; ditto filling (OCR misreads `11`, `M`, `of` only in text columns; a numeric moisture `1` is kept), unknown QC results stay unknown, rows with missing machines, invalid weights or partly invalid date codes cannot be saved, resumable PDF jobs |
| `insights_test.dart` | 7 | The dashboard spec from Gemini is validated against a whitelist; invalid replies fall back to the on-phone dashboard |
| `weekly_report_test.dart` | 6 | Weekly numbers (only the chosen Mon–Sun week, comparison with the previous week, defects, weakest section), model JSON parsed into 7 slides, template fallback when the reply is not JSON, Urdu deck |
| `cloud_models_test.dart` | 4 | Newest cloud model tried with a time limit, switch to the fallback model on errors or stalls, 5-minute cooldown, errors reach the caller |
| `auth_username_test.dart` | 3 | Username or full email accepted; stray spaces ignored |
| `offline_password_hash_test.dart` | 3 | Offline sign-in stores a salted PBKDF2 hash; wrong passwords and malformed hashes rejected |
| `demo_isolation_test.dart` | 3 | Demo data and sample readings never sync and are cleared before a real sign-in; reading deletions go to the right collection |
| `overnight_shift_test.dart` | 2 | A 02:00 night-shift reading belongs to the shift's start day; Today counts the active night shift |
| `boundary_test.dart` | 15 | Boundary values: colour thresholds, humidity physical limits, custom limits, shift changeover and year end, week edges, empty week, fallback cooldown |
| `pptx_export_test.dart` | 1 | The PowerPoint writer produces slides, images and escaped speaker notes; the file opens in `python-pptx` (2 slides, 16:9, notes intact) |
| `web_storage_test.dart` | 1 | Browser storage keeps rows across reopen |

### Coverage (lines in files loaded by the tests)

| Module | Coverage |
|---|---:|
| `presentation/` (weekly report, PPTX) | 95.8 % |
| `analytics/` | 94.4 % |
| `extraction/` | 89.0 % |
| `automations/` | 83.1 % |
| `assistant/` (parser, service, cloud fallback) | 81.7 % |
| `models/` | 19.6 % |
| `services/`, `providers/` (Firebase, storage, sync) | 0–12 % |
| **Overall** | **56.0 %** |

The decision-making code (what is understood, what is saved, what is sent to
the cloud) is well covered. Firebase-backed services are exercised by the
device tests below instead of unit tests.

## Boundary-value testing

Every limit is tested exactly at the limit, just inside and just outside it
(`test/boundary_test.dart`, `test/assistant_test.dart`).

| Limit | Inside / at | Outside | Where enforced |
|---|---|---|---|
| Temperature colour (default green ≤ 35 °C, yellow ≤ 40 °C) | 35 → green, 35.01 → yellow, 40 → yellow | 40.01 → red | App |
| Humidity colour (default green ≤ 50 %, yellow ≤ 55 %) | 0 → green, 50 → green, 50.01 → yellow, 55 → yellow | -0.01 → red, 55.01 → red | App |
| Custom thresholds | moving the limits moves every boundary | | App |
| Humidity input (0–100 %) | 0 and 100 accepted | 101 rejected with a message | App + server |
| Temperature input (assistant -10…70 °C, server -50…200 °C) | 70 accepted | 71 rejected; server rejects 200.5 and -51 | App + server |
| Not-a-number | — | `NaN`, `Infinity`, `-Infinity`, `1e400`, `"45"` (text) rejected | `parseFinite()` + server |
| Batch dictation | 19 readings keep collecting, the 20th opens the review | nothing saved before "haan" | App |
| Shift changeover (08:00 / 20:00) | 08:00 starts the morning; 20:00 starts the night | 07:59 still belongs to the previous night; 1 Jan 02:00 belongs to 31 Dec | App |
| Week (Mon 00:00 … Sun 23:59:59.999) | first and last moment included | the moment before / next Monday excluded; empty week does not divide by zero | App |
| Cloud fallback cooldown (5 min) | 4:59 → still fallback | 5:00 → newest model tried again | App |
| Undo window (10 min) | a reading changed just now can be deleted by its operator | an hour-old reading needs a manager | Server |
| Text sizes | product name ≤ 120 characters, ≤ 16 rows per report | longer rejected | Server |

## Tamper testing (server-side, `flutter_app/test_rules/`)

A web client can be modified in the browser, so the app's own checks are not
trusted on their own. The Firestore rules repeat the checks on the server,
and `npm test` in `flutter_app/test_rules/` runs them in the Firebase emulator
(also in CI):

| Attack | Result |
|---|---|
| Write humidity `NaN`, temperature `Infinity` / `-Infinity`, weight `NaN` / `Infinity` | Rejected |
| Humidity as text `"45"`, unknown section `hacked`, shift `midnight` | Rejected |
| Weight -1 or 100001, 121-character product name | Rejected |
| Good rows followed by a newest row with humidity 1e9 | Rejected |
| Viewer writes a reading; upload of demo data | Rejected |
| A new user creates their own profile as `admin`; an operator edits their role | Rejected (operator self sign-up allowed) |
| Operator deletes an hour-old reading or someone else's entry | Rejected (own entries and just-saved readings allowed; managers allowed) |
| A user registers a push token for another user, adds extra fields, or reads tokens | Rejected (own token allowed) |

Result: **12/12 tests pass**.

## Black-box testing (behaviour, without looking at the code)

### Android: Galaxy A12 (SM-A127F, 720×1600, Android 13), release APK

| # | Scenario | Expected | Result |
|---|---|---|---|
| 1 | Fresh install, launcher | PMA box-logo icon, warm splash, animated login | Pass |
| 2 | "Try the demo, no login" | Demo admin with 3 weeks of sample data; Dabba's tour starts | Pass |
| 3 | Dabba tour: Next ×4, Skip, manual tab change during tour | Tour follows the tab; never repeats after finishing | Pass |
| 4 | Assistant: tap example "Peri Peri ki humidity 45 dal do" | Saved in fast mode (green), Urdu receipt, Rules badge | Pass |
| 5 | Assistant: "why does high humidity make chips soggy" (online) | Two-line English + Urdu answer, **Cloud** badge, nothing saved | Pass |
| 6 | Cloud model overloaded | Log `gemini-3.8-flash failed, using gemini-3.5-flash-lite`; answer still arrives | Pass |
| 7 | On-device model status (A12 has no Nano) | `on-device model (preview): unavailable`; status says cloud | Pass |
| 8 | App Check with the judge token | Token registered; no "failed to exchange" after registration | Pass |
| 9 | Sections → Chips | Quick reading dialog starts empty with "Use last"; named QC chips | Pass |
| 10 | Insights → Build AI dashboard | Loading card, then dashboard or on-phone fallback | Pass |
| 11 | Weekly presentation → Build | 7 slides "Written by cloud Gemini" with real numbers | Pass |
| 12 | Presentation → Export | Share sheet offers `PMA-weekly-2026-11-23.pptx` (PowerPoint) | Pass |
| 13 | Back from Assistant / Insights / Sections | Returns to Today first, then leaves | Pass |
| 14 | Leaving the Assistant while it listens | Mic, speech and Live stop | Pass (code + manual) |
| 15 | Admin tools / menu on Sections | White icons, rich menu with icons and hints | Pass |
| 16 | Sign out from Today's avatar | Account menu → Sign out | Pass |

### Web: Chrome

| # | Scenario | Result |
|---|---|---|
| 1 | Animated loader while the app downloads, then animated login | Pass |
| 2 | Desktop (1440×900): sidebar, pages open beside it, Today in two columns | Pass |
| 3 | Desktop: "Need help?" opens Dabba's side panel | Pass |
| 4 | Desktop login scrolls from anywhere in the window | Pass |
| 5 | Weekly presentation built with cloud Gemini; Export downloads the `.pptx` | Pass |
| 6 | Phone size (390×844): same flows as Android | Pass (Playwright walk) |

### AI extraction on real scanned sheets (Firebase AI Logic)

Two pages of the factory's old handwritten "Daily process monitoring packing
report" (scanned PDFs, rotated, full of ditto marks) were sent through the
same prompt the app uses, to `gemini-3.5-flash-lite` via the Firebase AI
Logic endpoint. Only 6 small calls were used (about 13k tokens) to keep quota
for the demo.

| Check | Page 1 (Chips, shift B) | Page 2 (shift A) |
|---|---|---|
| Rows found | 13 of 13 | 5 of 6 (one short repeat row missed) |
| Date, shift | Correct | Shift correct; year read as 20 instead of 26 |
| Weights, moisture, printing, remarks | Read correctly | Read correctly |
| Ditto marks | Returned as `"` and filled by `DittoFill` | Same |
| Columns | Shifted one to the right | Shifted one to the right |

Finding: operators write one column to the right of the printed headings
(machine under "Sr#", price under "Mach#", time under "Rs"). The model copies
by heading, so the whole page arrived shifted. A longer prompt describing the
layout fixed page 2's missing row but made page 1 worse, so the prompt was
kept and the app now repairs the shift itself (`ColumnShift` in
`lib/extraction/extracted_form.dart`, unit-tested with the real rows). Every
extracted page still goes through the review grid before anything is saved.

**On the phone (30 Nov, release APK, Bulk PDF of the same sheet).** The in-app
model (`gemini-3.8-flash`) misaligned the page differently from the lab test:
the date code landed in Wt 1, every weight sat one column right, and the
stacked first weight ("21/20") was copied as one cell, so all 13 rows failed
validation. v1.0.2 repairs both patterns from the cell contents
(`ColumnShift.repairTail`, `WeightCells`), with tests built from those rows.
After the fix, 9 of 13 rows were ready to save. The other 4 were correctly
flagged for a person: "Potato Sticks" is not in the demo catalogue, and one
date cell held a stray ";". Model output varies from run to run, which is
why every extracted page goes through the review grid before anything is
saved.

### Independent reviews

- **CodeRabbit** (CLI) reviewed all of this release's commits and reported
  17 findings (undo vs. delete permissions, admin account creation, Live
  confirmations and corrections, one shared AI channel, overnight counts,
  grounding slide numbers in computed facts, retry after a failed save,
  OCR ditto vs. numeric moisture, partial date codes, demo cleanup, seeding
  overlap, deletion routing, screen-reader tab actions, iPad share anchor,
  and the App Check token in the judge APK). All were fixed except the last,
  which is a deliberate hackathon trade-off documented in
  [SECURITY.md](../SECURITY.md); a second CodeRabbit pass reviewed the fixes.
- **CodeRabbit, leftover files** (Cloud Functions, CI and templates, design
  scripts, docs, and the newest app commits): 8 findings. Fixed: manager
  alerts could be received by any phone that joined the FCM topic (now
  server-side role check), failed pushes were not retried, Node.js 20 runtime
  retired, column-shift repair could drop a value or move an aligned row,
  missing reCAPTCHA define in a doc command, fast-mode wording in the
  submission. Not changed: one docs finding claimed the iOS judge token is
  ignored, but `main.dart` reads it for Apple devices too.
- **Codex as a hackathon judge** (code + screenshots) and as a
  "Best Android App" judge (15 phone screenshots + Android code). Their
  must-fix items (role-based Firestore rules, demo isolation, paper-import
  validation, Live confirmation, night-shift dates, Back button, audio on tab
  change, TalkBack labels, cut-off text, Dabba overlap) were fixed and
  re-checked on the phone.

## Performance

Measured on the Galaxy A12, a low-end phone, with the release APK.

| Metric | Result |
|---|---|
| Cold start (`am start -W`, first launch) | 2.1 s |
| Warm start | 0.88–0.90 s |
| Frame time while scrolling the animated Today screen (SurfaceFlinger) | median 16.7 ms (60 fps), **0 % of frames over 33 ms** |
| Memory (total PSS) | 131 MB |
| Assistant: clear command (rules, offline) | instant, no network |
| Cloud answer, fallback model | ~2–3 s (`gemini-3.5-flash-lite`) |
| APK size (v1.0.1 release) | universal 116 MB (121,611,949 bytes); arm64-only split 46 MB (48,386,607 bytes) |

Web (Lighthouse 12, simulated slow 4G and 4× CPU throttling, local build):

| Category | Score |
|---|---:|
| Performance | 60 |
| Accessibility | 92 |
| Best practices | 82 |
| SEO | 100 |

First contentful paint 0.7 s (the animated loader) and no layout shift. The
blocking time comes from starting Flutter's ~5 MB app bundle, typical for
Flutter web. CanvasKit is served with the app, so it does not depend on
Google's CDN.

Design choices that keep the app fast without losing accuracy:
- Clear commands are answered by the on-phone rules at once; the model is only
  asked when the rules are unsure.
- Offline without Nano, the model is skipped instead of waiting for a timeout.
- The newest cloud model gets a short time limit; on failure the app uses a
  fast fallback for 5 minutes.
- Animations stop when the system asks for reduced motion.

### iOS (CI, 30 Nov)

The `iOS build` workflow (`.github/workflows/ios.yml`) compiles PMA for the iOS
Simulator on a GitHub-hosted macOS runner (unsigned), installs it on an iPhone
simulator, launches it and uploads a screen recording. The app starts, shows
its splash and reaches the login screen
([screenshot](../design/ui-handoff/ios/01-login-iphone-simulator.png)).
Recent Firebase iOS SDKs ship through Swift Package Manager, so the workflow
enables SPM and installs CocoaPods only for plugins without SPM support. AI on
iOS uses cloud Gemini through Firebase AI Logic; Apple Foundation Models are
not bridged.

## Known limits

- **On-device Gemini Nano 4** needs a supported phone with the AICore
  developer preview (for example Pixel 9 / 10). The test phone and Android
  emulators do not have AICore, so on-device runs could not be recorded here;
  the app detects this and uses the cloud.
- On web, Urdu text needs Google's font service (Flutter fetches fallback
  fonts on demand); without it Urdu shows as boxes.
- Firebase-backed services (sync, auth) are covered by device tests, not unit
  tests.
- **Gemini Nano has not run on our test hardware.** The Galaxy A12 has no
  AICore, and Android emulators can't run Nano, so the demo shows the rules
  engine (offline) and cloud Gemini. The on-device path (`PREFER_ON_DEVICE`,
  model download and warm-up, `inferenceSource` badge) is in
  `MainActivity.kt` and runs on supported phones such as the Pixel 9 / 10.
- On-device answers are validated by the app's own JSON parser, not by a
  response schema; anything that fails validation falls back to the rules
  parser, never to an unchecked save.
- Speech-to-text uses the phone's recognizer; fully offline voice needs the
  phone's offline speech pack. Typing works everywhere.
- Demo scope: anyone can create an operator account to try synced data, and
  every signed-in user can read the shared factory records. A production
  deployment would use invitations and per-factory access.
- A bulk PDF import uses one section and shift per review; mixed-shift batches
  should be imported separately. Saving the same pages twice creates
  duplicates.
- Phone automations run while the app is open; alerts when every phone is
  closed need the (undeployed) Cloud Functions.
- Temperature/humidity reports are shared by design (several operators add
  rows to one shift report), so operators can edit them; packing entries can
  be edited only by their owner or a manager.
- Manager push alerts need the Cloud Functions, which need the Blaze plan and
  are not deployed for the hackathon project. One minor CodeRabbit note is
  open there: if re-registering a phone's push token fails midway, the token
  refresh listener stays off until the next app start.
- The Firestore rules in this repo (server-side ranges, push tokens) are
  tested in the emulator and deployed to the live project on 30 Nov 2026.

## How to repeat

```bash
cd flutter_app
flutter analyze
flutter test --coverage
flutter build apk --release
flutter build web --release --no-web-resources-cdn --dart-define=RECAPTCHA_ENTERPRISE_SITE_KEY=6LeNki8uAAAAAHPpk3JriVNvkElm-moNYZXjdeYt
python -m http.server 8787 --directory build/web    # then:
node tools/playwright/screens.mjs http://127.0.0.1:8787 build/screens
```
