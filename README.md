# PMA — Packing & Monitoring App

[![CI](https://github.com/MuhammadTayyabNasir/BuildHybridAI/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/MuhammadTayyabNasir/BuildHybridAI/actions/workflows/ci.yml)
[![CodeQL](https://github.com/MuhammadTayyabNasir/BuildHybridAI/actions/workflows/codeql.yml/badge.svg?branch=main)](https://github.com/MuhammadTayyabNasir/BuildHybridAI/actions/workflows/codeql.yml)
[![Security](https://github.com/MuhammadTayyabNasir/BuildHybridAI/actions/workflows/security.yml/badge.svg?branch=main)](https://github.com/MuhammadTayyabNasir/BuildHybridAI/actions/workflows/security.yml)
[![OpenSSF Scorecard](https://api.securityscorecards.dev/projects/github.com/MuhammadTayyabNasir/BuildHybridAI/badge)](https://securityscorecards.dev/viewer/?uri=github.com/MuhammadTayyabNasir/BuildHybridAI)
[![License: MIT](https://img.shields.io/badge/license-MIT-orange.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-1.0.2-ff6a3d.svg)](CHANGELOG.md)
![Flutter](https://img.shields.io/badge/Flutter-3.41-02569B?logo=flutter)
![Firebase AI Logic](https://img.shields.io/badge/Firebase%20AI%20Logic-Gemini%20Nano%204%20%2B%20Cloud-FFCA28?logo=firebase)
![Platforms](https://img.shields.io/badge/platforms-Android%20%7C%20Web%20%7C%20iOS-555)

![PMA: Dabba the box robot next to a phone showing the PMA dashboard](design/generated/devpost_thumbnail.png)

PMA is a voice-first logbook for snack-factory floor staff. Operators speak or
type in Urdu, Roman Urdu or English — *"Peri Peri section ki humidity 45 dal
do"*, *"aaj main ne kitni entries ki?"*, *"aaj meri koi entry miss to nahi
hui?"* — and PMA records temperature/humidity readings, answers questions about
their own entries, and opens the right sheet. It is built for the
#BuildHybridAI 2026 hackathon on Firebase AI Logic hybrid inference.

## Screenshots

| Today | Assistant | Sections | Weekly presentation |
|---|---|---|---|
| ![Today](docs/screenshots/android/02-today.png) | ![Assistant](docs/screenshots/android/06-assistant-saved.png) | ![Sections](docs/screenshots/android/09-sections.png) | ![Presentation](docs/screenshots/android/21-presentation-deck.png) |

Desktop: ![Desktop Today](docs/screenshots/desktop/d03-today.png)

More in [`docs/screenshots/`](docs/screenshots/).

## For judges: try it in 2 minutes

1. **Web (Chrome):** open **https://buildhybridai-e2cc2.web.app** and tap
   **Try the demo (no login)**. It opens a local demo admin with three weeks of
   made-up data. The sample data stays in the browser (AI requests still go
   to Gemini when the cloud path is used).
2. **Android:** install `PMA-1.0.1-arm64.apk` (or `-universal.apk` for older
   phones) from the [latest release](https://github.com/MuhammadTayyabNasir/BuildHybridAI/releases/latest) (Android 8+), tap
   **Try the demo**, open the **Assistant** tab and tap an example, or type
   *"Peri Peri ki humidity 45 dal do"* → saved and read back (fast mode;
   turn it off in the assistant to confirm every reading).
3. Ask something that is not a command, e.g. *"why does high humidity make
   chips soggy?"*, to see a model answer in English and Urdu with its
   **On-device / Cloud / Rules** badge.

## How it uses Firebase AI Logic hybrid inference
![PMA architecture: clients, Firebase AI Logic hybrid routing (Gemini Nano on device, cloud Gemini, offline rules), features and Firebase services](docs/diagrams/architecture.png)

The factory floor is often offline, so understanding the operator has to work
on the phone:

| Situation | What answers | Badge |
|---|---|---|
| Android phone with Gemini Nano 4 | On-device **Gemini Nano 4** (`OnDeviceModelOption.PREVIEW`, nano-v4-full) through Firebase AI Logic (`InferenceMode.PREFER_ON_DEVICE`) | **On-device** |
| No Nano on the phone, network available | Cloud Gemini (`gemini-3.8-flash`, switching to `gemini-3.5-flash-lite` when it is overloaded) through the same call | **Cloud** |
| No Nano and no network | Deterministic rules parser (Urdu / Roman Urdu number words, keywords) | **Rules** |

The model only turns words into a strict JSON intent (`count_entries`,
`find_missing_entries`, `add_th_reading`, `add_packing_entry`, `open_screen`,
`unknown`) using a response schema. The app then validates it deterministically
— known section, physically possible range, green/yellow/red thresholds — and
reads it back by voice and on screen. In **fast mode** (on by default) a confidently parsed, all-green reading is
saved at once and read back with an *"undo"* option; yellow, red and unclear
readings always wait for *"haan / okay / theek hai"*. *"Nahi"* cancels and
*"nahi 48 karo"* corrects and re-confirms. Each answer shows which engine
produced it.

Flutter's `firebase_ai` package has no hybrid mode, so the Android Firebase AI
Logic SDK (`firebase-ai` 18.2.0 + `firebase-ai-ondevice`) runs in
[`MainActivity.kt`](flutter_app/android/app/src/main/kotlin/app/pma/monitor/MainActivity.kt)
behind a MethodChannel, and reports the SDK's `inferenceSource` back to Dart.
It selects Gemini Nano 4 explicitly (`OnDeviceConfig(modelOption =
OnDeviceModelOption.PREVIEW)`), checks and downloads that model through the
model's `onDeviceExtension`, warms it up once it is ready, rechecks after a
download and when the app resumes, and shows AICore's model name in the
assistant's status strip. Phones without Nano 4 go straight to the cloud
instead of probing the local model on every call.
App Check protects every call (debug provider in debug builds, Play Integrity
in release).

## What works today

- **PMA assistant** (dashboard → *Ask PMA*): mic + text box, Urdu (ur-PK) and
  English speech-to-text and text-to-speech, source badge on every answer
- Temperature / humidity readings by voice with read-back, confirm, cancel,
  correct, red-value warnings, **fast mode** (by voice or setting; red values,
  settings changes, deletes and low-confidence parses still ask) and **undo**
- *How many entries did I make* and *did I miss any entry* answered from local
  storage, against an admin-defined schedule (default: temperature + humidity
  once per morning and night shift per section)
- *"Peri Peri ki sheet kholo"* opens that section's sheet
- Questions that are not commands (*"why does humidity make chips soggy?"*)
  get a two-line English + Urdu answer from Nano or the cloud; nothing is ever
  saved from that path
- Audit fields on every assistant reading: who, when, source, confirmed by
- Everything is local-first (SQLite) and syncs to Firestore when online

- **Insights** tab: cloud Gemini (`ONLY_IN_CLOUD`) builds a dashboard from
  aggregated, name-free numbers as a small JSON spec (KPIs, line/bar charts,
  actions, spoken explanation). The app validates it against a whitelist,
  renders it with its own charts and reads the explanation aloud in Urdu or
  English. A one-line summary runs on-device; with no model the phone builds
  the same dashboard deterministically.
- New look: gradient hero with big numbers and trend pills, *Today* view of
  what is still missing this shift, and a floating pill navigation bar.

- **Batch dictation**: *"batch shuru karo"*, up to 20 readings, *"bas"*, one
  read-back, fix by item number.
- **Automations** (Today → Automations): daily reminders, shift-end
  missed-reading checks and condition alerts (above / below a value or the red
  limit). Rules run on the phone every minute, offline too, through a
  deterministic engine; Gemini can only *suggest* rules, which stay paused until
  an admin approves them. Manager alerts queue offline and go to Firestore;
  Cloud Functions in [`functions/`](functions/README.md) push them over FCM and
  run a server-side shift-end check (needs the Blaze plan).
- **Paper forms** (Today → Scan paper forms): photo → on-device ML Kit OCR →
  Gemini Nano structures the rows (cloud vision as fallback); bulk scanned PDF
  → cloud Gemini page by page with retry and resume. Ditto marks are filled
  from the row above, and every row is reviewed in an editable grid before it
  becomes a packing entry.
- **Chrome web build**: browser storage instead of SQLite, and Chrome's
  built-in Gemini Nano (Prompt API) on-device with cloud Gemini fallback.

| Platform | On-device model | Fallback |
|---|---|---|
| Android | Gemini Nano via Firebase AI Logic (Kotlin bridge) | Cloud Gemini, then rules |
| Chrome (bonus, not the submitted platform) | Chrome's built-in model through the Prompt API, called directly | Cloud Gemini via Firebase AI Logic, then rules |
| iOS ([build guide](docs/IOS_BUILD.md)) | — (Apple Foundation Models not bridged yet) | Cloud Gemini via Firebase AI Logic, then rules |

- **Gemini Live** (Assistant → *Live*, online): talk freely in Urdu or English
  and get a natural spoken reply you can interrupt. Gemini Live (Firebase AI
  Logic `liveGenerativeModel`) only handles the conversation; every request
  goes to the app through one function call (`pma`), so the same validation,
  read-back and *"haan before saving"* rule apply and the model can only say
  "saved" when the app saved.
- **Voice packing checks**: *"chips machine 3 masala weight 50 51 49 50
  leakage theek printing theek"*; missing details are asked one at a time and
  the check is read back with green/yellow/red before saving.
- **Dabba**, the box-robot mascot, shows what the assistant is doing
  (listening, thinking, speaking, happy after a save, worried at a red value).
- **Weekly presentation** (Insights → Weekly presentation): pick a week; the
  numbers are computed on the phone, cloud Gemini writes a 7-slide review
  (English or Urdu), the app draws the charts, Dabba presents it aloud, and it
  exports as a real PowerPoint file with speaker notes.
- **Dabba guide**: a first-start tour of every tab, and "explain this page"
  anytime (bottom sheet on phones, side panel on desktop).
- **Desktop layout**: a persistent sidebar; pages open next to it, Today in
  two columns.
- **Try the demo**: a local demo admin with three weeks of made-up data, no
  account needed (for judges and UI tests).

## 3-minute demo script

| Time | Show |
|---|---|
| 0:00–0:20 | The problem: paper packing sheets, no internet on the floor. Splash → login → **Try the demo**. |
| 0:20–0:55 | Phone in airplane mode: Assistant, say *"Peri Peri ki humidity 45 dal do"* → Dabba reads it back → *"haan"* → saved (badge **Rules/On-device**). *"aaj meri koi entry miss to nahi hui?"* → lists the missing evening reading. |
| 0:55–1:25 | Voice packing check with a red weight → Dabba looks worried → *"nahi, weight 50"* → read back again → save. |
| 1:25–2:05 | Back online: **Live** → talk in Urdu, interrupt it mid-sentence, ask *"aaj ki report kya hai"*. Point at the badge switching to **Cloud**. |
| 2:05–2:35 | Insights: **Build AI dashboard** → cloud Gemini picks KPIs and charts, explains them aloud. |
| 2:35–3:00 | Scan a paper form → review grid → save; Automations suggestion approved; desktop web view with the side rail. |

## UI check

`tools/playwright/screens.mjs` opens the web build in Chrome, uses the demo,
and saves screenshots of every screen at phone (390×844) and desktop
(1440×900) size into `flutter_app/build/screens/`.

## Run it

```bash
cd flutter_app
flutter pub get
flutter run        # Android device or emulator (API 26+)
flutter run -d chrome   # web
```

On-device inference needs a phone that supports Gemini Nano through Firebase
AI Logic; other phones use the cloud model. Register the App Check debug token
printed in logcat in the Firebase console before trying AI in a debug build.
Firebase setup notes: [flutter_app/SETUP.md](flutter_app/SETUP.md). All demo
data is synthetic (Settings → test data).

## Pre-existing work

PMA is built on the author's own Flutter packing/process monitoring app,
written before the submission period (before Nov 11, 2026) and never deployed
publicly. It is imported unchanged in commit
[`133150f`](https://github.com/MuhammadTayyabNasir/BuildHybridAI/commit/133150f)
("Import pre-existing packing monitor app as baseline (built before Nov 11)"),
minus API keys, product photos and a third-party logo.

**Already existed:** login and roles, sections and machines, packing entry
forms and Excel-style sheets, temperature/humidity forms with admin
thresholds, offline SQLite storage with Firestore sync, Excel report export,
and analytics screens.

**Built during #BuildHybridAI (after Nov 11):** the rename to PMA and neutral
assets; the move to the hackathon Firebase project with App Check; the Kotlin
Firebase AI Logic hybrid bridge (on-device Nano / cloud fallback with source
reporting and a JSON response schema); the Urdu / Roman Urdu / English intent
pipeline with a deterministic rules fallback; the voice assistant with
confirm-before-save, corrections, fast mode, undo and audit fields; missed-entry
schedules; insights dashboards; batch dictation; automations and Cloud
Functions; paper-form extraction; and the Chrome web build. `git log`
on this branch shows each step.

## Project structure

```
flutter_app/
  lib/
    assistant/        voice assistant, hybrid AI (Kotlin bridge / Chrome / cloud), rules parser, Gemini Live
    analytics/        metrics and the Insights dashboard spec
    automations/      on-device rules engine and cloud alerts
    extraction/       paper-form extraction (OCR + Gemini, ditto filling)
    presentation/     weekly report engine, PPTX writer
    screens/          UI (home, assistant, insights, sections, settings, admin, presentation)
    ui/               design system (pma_ui.dart), Dabba mascot and guide, animated hero
  android/            Kotlin Firebase AI Logic bridge (MainActivity.kt)
  ios/                iOS project (see docs/IOS_BUILD.md)
  test/               unit tests (flutter test)
  tools/playwright/   screenshot walk of the web build
functions/            Cloud Functions (manager push alerts, server shift checks)
design/               3D art prompts and generated originals
docs/                 architecture, submission text, iOS guide, screenshots
```

## Testing and quality

Full report: [docs/TESTING.md](docs/TESTING.md).

- **White-box:** 116 unit tests (`flutter test`), including boundary-value tests, covering the Urdu / English
  parser, confirm-before-save rules, fast mode, automations, paper-form
  extraction, the weekly report and the PowerPoint writer. Core logic
  coverage 82–96 % (overall 58.5 %, reported by CI on every run).
- **Tamper tests:** Firestore rules re-check every number on the server
  (finite, in range, known sections); 12 emulator tests of tampered writes
  (`NaN`, `Infinity`, wrong types, self-promotion) all rejected.
- **Static analysis and reviews:** `flutter analyze` clean, `dart format`
  enforced; CodeQL; CodeRabbit (6 rounds, every finding fixed or explained)
  and Codex reviews.
- **Black-box:** release APK on a Galaxy A12 (16 scenarios: demo, tour,
  voice entry, cloud answers and fallback, App Check, presentation and
  export, Back, sign-out) and Chrome at phone and desktop sizes; Playwright
  walk of every screen.
- **Performance (Galaxy A12):** warm start 0.9 s, 60 fps while scrolling the
  animated home (0 % of frames over 33 ms), 131 MB memory. Web Lighthouse:
  accessibility 92, SEO 100, first paint 0.7 s.
- **CI/CD pipeline (GitHub Actions):**

  | Workflow | Runs on | Checks |
  |---|---|---|
  | [CI](.github/workflows/ci.yml) | every push and PR | `dart format`, `flutter analyze`, 116 unit tests with coverage, web and Android builds, Firestore rules in the emulator (12 tamper tests), Cloud Functions syntax + tests |
  | [CodeQL](.github/workflows/codeql.yml) | push, PR, weekly | security-and-quality queries for the JavaScript code and the workflows |
  | [Security](.github/workflows/security.yml) | push, PR, weekly | gitleaks secret scan of the full history, OSV-Scanner on every lockfile, dependency review on PRs |
  | [OpenSSF Scorecard](.github/workflows/scorecard.yml) | push, weekly | supply-chain practices, published score |

  All actions are pinned to commit SHAs; Dependabot raises security fixes for
  pub and npm and one grouped monthly update for the actions.

## Versioning and releases

PMA follows [Semantic Versioning](https://semver.org). The current version is
**1.0.1** (`flutter_app/pubspec.yaml`); changes are listed in
[CHANGELOG.md](CHANGELOG.md) and releases are tagged `vX.Y.Z`. Every push runs
[CI](.github/workflows/ci.yml): `flutter analyze`, `flutter test`, and web and
Android builds.

## Contributing and security

See [CONTRIBUTING.md](CONTRIBUTING.md), [SECURITY.md](SECURITY.md) and the
[code of conduct](CODE_OF_CONDUCT.md).

## Project resources

- [Idea, audience and demo plan](IDEA.md)
- [Official hackathon and technical sources](guides/README.md)
- [Third-party resources and attribution](THIRD_PARTY_NOTICES.md)
- [Architecture](docs/ARCHITECTURE.md) and [diagrams](docs/diagrams/) · [Devpost submission text](docs/SUBMISSION.md) · [Demo video guide](docs/VIDEO_GUIDE.md) and [script](docs/VIDEO_SCRIPT.md) · [UI hand-off](design/ui-handoff/)
- [3D art prompts](design/ASSET_PROMPTS_V2.md) (images generated with an AI image model; originals in `design/generated/`)

## License

Original project material is available under the [MIT License](LICENSE).
Included third-party material retains its own license and attribution.
