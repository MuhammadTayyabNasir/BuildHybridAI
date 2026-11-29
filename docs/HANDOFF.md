# PMA — handoff (read this first in a new session)

Last updated 2026-11-29. Everything below is also true for a new Claude
account or a new machine: clone the repo, check out `pma-pivot`, read this.

> **Prompt to paste into a new Claude session:**
> "Read docs/HANDOFF.md in this repo and continue the PMA hackathon work from
> the 'Left to do' list. Work on branch pma-pivot, keep commits small and
> verified (flutter analyze, flutter test, flutter build web), push after each."

## 1. What this is

**PMA — Packing & Monitoring App**, the entry for the **#BuildHybridAI 2026**
hackathon (Firebase AI Logic hybrid inference).
**Deadline: Mon Nov 30 2026, 2:00 PM PT** (Tue Dec 1, 3:00 AM Pakistan time).
Rules and judging criteria are in `guides/` (contest-overview, judging,
submission, official-rules).

Snack-factory floor staff speak or type in **Urdu, Roman Urdu or English**
("Peri Peri ki humidity 45 dal do", "aaj meri koi entry miss to nahi hui?").
On the phone (often offline) AI turns words into entries that are read back
and saved only after "haan". In the office (online) cloud Gemini builds
dashboards, explains them aloud, and Gemini Live gives a natural voice
conversation.

- Repo: `github.com/MuhammadTayyabNasir/BuildHybridAI`, branch **`pma-pivot`**
  (last commit at handoff: `42a3514`). `main` still holds the old Bill Saathi
  banking MVP — PMA must be merged or made the default branch before submitting.
- The app is in `flutter_app/`. Pre-existing work: the author's own
  packing-monitor app (never used commercially), imported unchanged as commit
  `133150f`; everything after it was built during the hackathon.
- Push as the repo owner (MuhammadTayyabNasir). The `bsse23018` GitHub
  account has no write access.

## 2. How it is built

See `docs/ARCHITECTURE.md` for the diagram. Short version:

| Piece | Where |
|---|---|
| Hybrid AI on Android | `android/app/src/main/kotlin/app/pma/monitor/MainActivity.kt` (Firebase AI Logic Android SDK: Gemini Nano `PREFER_ON_DEVICE` when ready, else `ONLY_IN_CLOUD` `gemini-3.8-flash`, falling back to `gemini-3.5-flash-lite` when overloaded; see `lib/assistant/cloud_models.dart`) ↔ `lib/assistant/hybrid_ai.dart` |
| Hybrid AI on Chrome | `lib/assistant/chrome_hybrid_ai.dart` (built-in Prompt API) + `cloud_hybrid_ai.dart` |
| Assistant logic | `lib/assistant/assistant_service.dart`, `rules_parser.dart` (offline Urdu/English parser), `packing_voice.dart` |
| Gemini Live | `lib/assistant/live/` (one function tool `pma(command)` into AssistantService) |
| Voice I/O | `lib/assistant/voice_io.dart` (speech_to_text, flutter_tts, Google TTS for Urdu) |
| Insights | `lib/analytics/`, `lib/screens/analytics/insights_screen.dart` |
| Automations | `lib/automations/`, Cloud Functions in `functions/` (not deployed) |
| Paper forms | `lib/extraction/`, `lib/screens/extraction/` |
| Design system / mascot | `lib/ui/pma_ui.dart` (PmaAppBar, cards, rail, charts), `lib/ui/dabba_mascot.dart` |
| Demo mode | `lib/services/demo_data.dart` ("Try the demo" on login) |
| UI check | `flutter_app/tools/playwright/screens.mjs` |

## 3. Run and verify

```bash
cd flutter_app
flutter pub get
flutter analyze            # must say "No issues found"
flutter test               # 61 tests pass at handoff
flutter run -d <android-device-id>
flutter build web --release --dart-define=RECAPTCHA_ENTERPRISE_SITE_KEY=6LeNki8uAAAAAHPpk3JriVNvkElm-moNYZXjdeYt
```

Web screenshot check (phone 390×844 and desktop 1440×900, uses Try the demo):

```bash
python -m http.server 8787 --bind 127.0.0.1 --directory build/web   # in another shell
node tools/playwright/screens.mjs http://127.0.0.1:8787 build/screens
```

Stop the server before rebuilding (Windows locks the files). CodeRabbit CLI:
`cr review --uncommitted --include-untracked --dir flutter_app`.

## 4. Firebase setup (already done)

- Project **`buildhybridai-e2cc2`**, **Spark** plan (the card failed for Blaze).
- Firestore Standard `(default)` in **Mumbai (asia-south1)**; rules from
  `flutter_app/firestore.rules` deployed.
- Auth email/password users `admin@pma.app` and `operator1@pma.app` (sign in
  with `admin` / `operator1`; passwords are the owner's).
- App Check: Android app (id still `app.billsaathi.demo`) registered, debug
  SHA-256 added, one phone's debug token registered; web app registered with
  reCAPTCHA Enterprise (site key above is public). New phones print a debug
  token in logcat that must be added in App Check → Manage debug tokens.

## 5. Decisions already made

- Platforms: Android (primary) + Chrome web. iOS later on a borrowed Mac mini
  (no iPhone, no iOS push). Windows skipped.
- Missed-entry schedule is admin-defined; default temperature + humidity once
  per morning and night shift per section.
- Always read back and confirm before saving; fast mode (setting or voice)
  skips only all-green, fully stated entries; red values, settings changes and
  deletes always ask. Batch dictation up to 20 items.
- Manager alerts: FCM through Cloud Functions (needs Blaze; functions must use
  region `asia-south1` to match Firestore). Without Blaze, alerts show in the
  app only.
- Demo mode is local-only, offered only where nobody has signed in, never
  uploads, and is wiped before a real login.
- UI: the orange-gradient PMA style on every screen; mascot "Dabba".

## 6. Done

- Pivot from banking MVP to PMA; rename and rebrand with the owner's logo.
- Hybrid AI (Android bridge, Chrome Prompt API, cloud, offline rules) with a
  fast path and no AI calls offline without Nano.
- Voice assistant: readings, full packing checks, counts, missed entries,
  daily report, open screens, last entry, product/machine lists; confirm,
  fast mode, batch, undo, audit fields; hands-free conversation mode.
- Gemini Live mode; Dabba mascot; insights dashboards; automations; paper-form
  extraction; Chrome web build; desktop layout; Try the demo.
- Same gradient header everywhere; Dabba empty states; judge-pass fixes.
- CodeRabbit review (12 findings fixed); analyze clean; 61 tests; web + debug
  APK builds pass; Playwright walk.
- Docs: README (features, hybrid explanation, 3-minute demo script),
  IDEA.md, docs/ARCHITECTURE.md, THIRD_PARTY_NOTICES (Syncfusion is not open
  source; pre-existing work), design/ASSET_PROMPTS_PMA.md.

## 7. Left to do

### Must, before the deadline
1. **Cloud AI errors**: fixed 2026-11-29 (3.8-flash overloaded → automatic fallback to 3.5-flash). Confirm on a phone.
   app online, read the `PMA-AI` lines in logcat, fix (model name, App Check
   token, API access). Gemini Live depends on this.
2. **Phone test**: Gemini Live (Urdu voice, interrupting), voice packing entry,
   conversation mode. Footage of "offline on-device AI" needs a Gemini Nano
   phone (Galaxy A12 is not one).
3. **Repo**: merge `pma-pivot` into `main` (or make it default), repo public,
   MIT license visible in the About section.
4. **Hosted demo**: e.g. Firebase Hosting `buildhybridai-e2cc2.web.app`
   (already allowed by the reCAPTCHA key).
5. **Video** ≤ 3 min, English subtitles, public on YouTube — follow the demo
   script in README.
6. **Devpost form**: description, platforms (Android + Web), pre-existing
   work summary, testing instructions (Try the demo), license URL, demo URL,
   video URL.

### Should
- `docs/SUBMISSION.md` with the Devpost text and a shot list.
- Dark mode (`pma_ui.dart` tokens, restore `ThemeMode.system`).
- Assistant: yesterday/week comparisons, "open" any tab, settings questions.
- Final Playwright pass and CodeRabbit review of the last changes.
- Blaze + `firebase deploy --only functions` (region `asia-south1`).

### Later
- iOS build; rename Android id to `app.pma.monitor` (new Firebase app);
  web push; replace Syncfusion.

## 8. Security

- Never commit secrets, the scanned sample PDFs, `.local/`, or build output.
- Rotate the Devpost tokens and the Azure Document Intelligence key that were
  shared earlier (outside this repo).
