# Devpost submission text: PMA

Copy each block into the matching field on the #BuildHybridAI 2026
submission form. Fields marked **(you)** need the author's own answer or
link.

## Project name

PMA: Packing & Monitoring App

## Tagline (short)

Speak it. Check it. Save it. A voice logbook for snack-factory floors that
understands Urdu and English on the phone with Gemini Nano 4, and in the
office with cloud Gemini.

## Thumbnail

`design/generated/devpost_thumbnail.png` (3:2).

## Built with

flutter, dart, kotlin, firebase-ai-logic, gemini-nano, gemini, gemini-live,
firebase-app-check, cloud-firestore, firebase-authentication,
cloud-functions, chrome-prompt-api, ml-kit, sqlite

---

## Description (project story)

### Inspiration

Packing lines in Pakistani snack factories still run on paper. Every shift,
an operator walks the floor and writes temperature, humidity and packing-check
results (weight, leakage, printing, moisture) on sheets that are typed in
later, if at all. Missed readings are found days later. Operators speak Urdu or
Roman Urdu, wear gloves and hairnets, and the floor often has no Wi-Fi. I had
built a packing-monitor app for one factory before this hackathon (it was
never deployed), and its biggest weakness was that nobody wanted to type
into forms on the floor.

### What it does

PMA lets floor staff **speak** instead of fill forms:

- *"Peri Peri section ki humidity 45 dal do"* → Dabba, the box-robot
  assistant, reads it back with a green/yellow/red status. Yellow, red or
  unclear readings wait for *"haan"*; in fast mode (default) a clear green
  reading is saved at once with *"undo"*. *"Nahi, 48 karo"* corrects it.
- *"Aaj meri koi entry miss to nahi hui?"* → lists the scheduled readings
  still missing this shift, computed on the phone.
- *"Chips machine 3 masala weight 50 51 49 50, leakage theek"* → a full
  packing check, with missing details asked one at a time.
- Batch dictation (up to 20 readings, one read-back), fast mode for all-green
  values, undo, and audit fields (who, when, which engine, who confirmed).
- **Gemini Live** for a natural, interruptible voice conversation when online;
  it can only act through one function call into the same validated
  assistant, so it can never "save" anything the app did not save.
- **Insights**: cloud Gemini builds a dashboard (KPIs, charts, actions) from
  name-free aggregates and explains it aloud in Urdu or English.
- **Automations**: shift-end missed-reading checks, red-limit alerts and
  reminders run on the phone, offline; Gemini may only *suggest* rules, which
  stay paused until an admin approves them.
- **Paper forms**: photograph an old sheet (on-device OCR + Nano) or upload a
  scanned PDF (cloud); ditto marks are filled and every row is reviewed
  before it becomes an entry.
- Works on Android (primary) and Chrome, phone and desktop layouts, with a
  "Try the demo" mode for judges.

### How we built it: Firebase AI Logic hybrid inference

Every answer in the app shows which engine produced it: **On-device**,
**Cloud** or **Rules**.

| Situation | Engine |
|---|---|
| Phone has Gemini Nano 4 | Firebase AI Logic `PREFER_ON_DEVICE` with `OnDeviceModelOption.PREVIEW` (Gemini Nano 4 Full) |
| No Nano 4, online | Same call, cloud `gemini-3.8-flash`; if it is overloaded, automatic switch to `gemini-3.5-flash-lite` for 5 minutes |
| Offline, no Nano | Deterministic Urdu / Roman Urdu / English rules parser |

- Flutter's `firebase_ai` package has no hybrid mode yet, so the Android
  Firebase AI Logic SDK (`firebase-ai` 18.2.0 + `firebase-ai-ondevice`) runs in
  a Kotlin bridge behind a MethodChannel. It selects Gemini Nano 4, checks,
  downloads and warms the model up, rechecks on resume, and reports the SDK's
  `inferenceSource` to Dart.
- Bonus web build: on Chrome the app calls Chrome's built-in model directly
  through the Prompt API, with Firebase AI Logic cloud Gemini as the fallback.
  (The Flutter Firebase AI Logic SDK does not expose web hybrid mode yet, so
  the submitted platform is Android.)
- The model only turns speech into a strict JSON intent with a response
  schema. The app validates it deterministically (known section, physically
  possible values, admin thresholds) before anything is read back or saved.
- Clear commands are answered instantly by the rules on the phone; the model
  is asked only when the rules are unsure, and never while offline without
  Nano, where it could only time out.
- Gemini Live (`liveGenerativeModel`) handles conversation; App Check protects
  every AI call; Firestore and Auth store and sync data; everything is
  local-first (SQLite / browser storage) and syncs when online.

### Challenges we ran into

- Roman Urdu has no fixed spelling ("paintalis", "45", "pentaalees"), so the
  offline parser handles number words and keywords, and the model handles
  the rest.
- The newest cloud model was often overloaded (HTTP 500 "high demand" or
  long stalls). We added a short time limit with an automatic switch to an
  older model, so operators are never left waiting.
- Our test phone (Galaxy A12) has no Gemini Nano, so the app had to stay fast
  and honest there: no on-device probing on every call, and a clear status
  strip saying which engine is available.
- Making a voice assistant safe for production data: yellow and red values,
  low-confidence parses and anything out of range always get a read-back and
  need an explicit yes, and Live can only act through the same validated path.
  Fast mode (on by default, implemented and tested) is the one exception: a
  confidently parsed, all-green reading is saved straight away, spoken back,
  and can be removed with "undo". Operators can switch fast mode off.

### Accomplishments that we're proud of

- A complete product rather than a demo screen: voice capture, review,
  automations, insights, paper import, desktop and phone, and a demo mode.
- English interface with native-language support where it matters on the
  floor: Dabba understands Urdu, Roman Urdu and English, and replies, read-backs
  and the weekly deck can be in English or Urdu.
- Paper forms tested on a real scanned sheet: 9 of 13 rows ready to save after
  automatic ditto filling and column repair; the other 4 were correctly flagged
  for a person.
- Dabba, a mascot that shows what the assistant is doing (listening,
  thinking, speaking, happy, worried).

### What we learned

On-device models are most useful when they do one narrow job well (here,
words → validated intent), and the app stays in charge of the data. A hybrid
design also needs a good answer for "no model at all".

### What's next

- Pilot with two operators and a QC supervisor; measure capture time and
  corrections against paper.
- Manager push alerts via Cloud Functions (written, needs the Blaze plan).
- iOS with Apple Foundation Models through Firebase AI Logic.

---

## Custom questions

| Field | Answer |
|---|---|
| Submitter type | Individual **(you: confirm)** |
| Country of residence | Pakistan **(you: confirm)** |
| Organization name | N/A |
| Project start date (MM-DD-YY) | 11-20-26 (hackathon work; first commit in this repo) |
| New or existing | Existing. This project did exist before Nov 11, 2026 |
| Platforms | **Android** (a Chrome web build is included as a bonus) |
| Demo URL | `https://buildhybridai-e2cc2.web.app` (Android APK: `https://github.com/MuhammadTayyabNasir/BuildHybridAI/releases/latest`) |
| License URL | `https://github.com/MuhammadTayyabNasir/BuildHybridAI/blob/main/LICENSE` |
| Age / eligibility / not an employee | **(you: tick only if true)** |

### If it existed before: what existed and what you built

PMA is built on my own Flutter packing/process monitoring app, written
before Nov 11, 2026 for one factory and never deployed or used publicly (no
public users). It is imported unchanged as commit 133150f
(https://github.com/MuhammadTayyabNasir/BuildHybridAI/commit/133150f).

Already existed: login and roles, sections and machines, packing-entry forms
and Excel-style sheets, temperature/humidity forms with thresholds, offline
SQLite storage with Firestore sync, Excel export and basic analytics.

Built during the submission period: the rename and redesign (PMA, 3D art,
Dabba mascot, phone and desktop layouts); the Firebase AI Logic hybrid bridge
(Gemini Nano 4 on-device, cloud fallback with automatic model switching,
source reporting, JSON response schema); the Urdu / Roman Urdu / English
voice assistant with read-back, corrections, batch, fast mode, undo and audit
fields; Gemini Live; missed-entry schedules; AI insights dashboards;
automations and Cloud Functions; paper-form extraction (on-device OCR + Nano,
cloud PDF); the Chrome web build with the Prompt API; App Check; and the
"Try the demo" mode. Each step is a separate commit after 133150f.

### How the project meets the main technology requirement

PMA's AI runs on Firebase AI Logic at runtime:

- Android: `MainActivity.kt` creates `Firebase.ai(backend =
  GenerativeBackend.googleAI()).generativeModel(..., onDeviceConfig =
  OnDeviceConfig(mode = InferenceMode.PREFER_ON_DEVICE, modelOption =
  OnDeviceModelOption.PREVIEW))`, which is Gemini Nano 4 on-device with cloud
  Gemini fallback, and calls `generateContent` for intent parsing (with a JSON
  response schema) and for summaries. The SDK's `inferenceSource` is shown on
  every answer.
- Chrome (bonus build, not the submitted platform): Chrome's Prompt API
  called directly on-device, with Firebase AI Logic
  (`FirebaseAI.googleAI().generativeModel`) as the cloud fallback.
- Gemini Live through Firebase AI Logic `liveGenerativeModel` with one
  function tool.
- App Check (debug provider in debug builds, Play Integrity / reCAPTCHA
  Enterprise in release) protects every call; Firestore and Firebase Auth
  store and sync the data.

### Testing instructions

No account needed: on the web demo or the Android APK, tap **Try the demo (no
login)**. It creates a local demo admin with three weeks of made-up data.
The sample data is not synced; AI requests still go to Gemini when the cloud
path is used.

1. Assistant tab → tap an example or type *"Peri Peri ki humidity 45 dal do"*
   → saved and read back (fast mode). Then *"aaj meri koi entry miss to nahi hui?"*.
2. Ask *"why does high humidity make chips soggy?"* → a cloud answer with its
   **Cloud** badge (switch EN/اردو in the assistant header for the language).
3. Insights tab → **Build AI dashboard** (needs internet).
4. Assistant → **Live** (needs internet and a microphone).

On-device inference needs an Android phone with Gemini Nano 4 (AICore
developer preview, e.g. Pixel 9 / 10); other phones use the cloud model and
the status strip says so. The release APK carries one App Check debug token
registered for this project (allowed by the hackathon rules), so AI features
work on any phone; it will be revoked after judging.

---

## Video shot list (3:00 max, English subtitles)

| Time | Shot |
|---|---|
| 0:00–0:15 | Title card (`design/generated/video_title.png`) → problem: paper sheets, offline floor. |
| 0:15–0:45 | Phone, airplane mode: *"Peri Peri ki humidity 45 dal do"* → read-back → *"haan"* → saved, badge **Rules** (or **On-device** on a Nano 4 phone). |
| 0:45–1:10 | *"Aaj meri koi entry miss to nahi hui?"* → missing list; red value → Dabba worried → correction. |
| 1:10–1:40 | Online: general question → **Cloud** badge; **Live** in Urdu, interrupt mid-sentence. |
| 1:40–2:10 | Insights → Build AI dashboard → spoken explanation. |
| 2:10–2:40 | Paper form scan → review grid → save; automation suggestion approved. |
| 2:40–3:00 | Desktop web view; recap of the hybrid table; repo + license. |
