# Demo video guide (3:00 max)

Everything you need to record, edit, upload and submit the PMA demo video.
Checked against Devpost on 29 Nov 2026 with the Devpost MCP.

| | |
|---|---|
| **Deadline** | **Mon 30 Nov 2026, 2:00 PM Pacific** (22:00 UTC, **Tue 1 Dec 3:00 AM Pakistan time**) |
| Length | 3:00 or less. Judges may stop at 3:00. Aim for 2:50. |
| Language | English, or English subtitles (add both: Urdu speech is shown with English captions). |
| Where | YouTube, **Public** (not Unlisted, not Private). Paste the link in the Devpost form. |
| Must show | The real app running on the platform you pick (Android first, web second), Firebase AI Logic in use, and the on-device / cloud handoff. |

Devpost's own advice for the last weekend: record Saturday, fill every field and
**submit Sunday**, and use Monday only for a final check. A submitted project can
still be edited until the deadline, so submit early and keep improving it.

## How the judges score (each 1–5)

| Criterion | What the video must prove | Where in the script |
|---|---|---|
| Technological implementation | Hybrid inference really runs: Nano on device, cloud fallback, offline rules; App Check; validated saves | 0:20–1:20 |
| Design | A complete product: login, Today, Dabba, sections, insights, deck, phone and desktop | Throughout, 2:30 |
| Potential impact | A real factory problem (paper sheets → Excel → PowerPoint for management) solved end to end | 0:00–0:20, 1:50–2:30 |
| Quality of the idea | Non-obvious use: Urdu voice on the floor, reading handwritten sheets, AI-written weekly review checked against real numbers | 1:20–2:30 |

## Before you record (30 minutes)

### Phone
- [ ] Install the latest APK from the v1.0.1 release (`PMA-1.0.1-arm64.apk` for modern phones).
- [ ] Settings → Display: screen timeout 10 min, brightness high, **Do Not Disturb on** (no notifications in the video).
- [ ] Set the phone language to English so system dialogs read well; speak to Dabba in Urdu / Roman Urdu.
- [ ] Sign in with a real account (synced data). Keep "Try the demo" as a backup if Wi-Fi fails.
- [ ] Open the assistant once and check the status line shows the engine (**On-device** on a Nano 4 phone, otherwise **Cloud**/**Rules**).
- [ ] Have one scanned sheet ready on the phone (a page from the old PDFs; crop it so no names show) for the paper-form scene.
- [ ] Clear recent apps; charge above 60%.

### Screen recording
- Easiest: Android's built-in screen recorder (Quick settings → Screen recorder → **with media + microphone**).
- Better quality on the laptop: `scrcpy --record pma.mp4` (shows the phone on the laptop, records at full frame rate).
- Or with the Android Studio adb (no install):

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" shell screenrecord --bit-rate 12000000 /sdcard/pma1.mp4
```

  `screenrecord` stops after 3 minutes; record each scene separately, then pull:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" pull /sdcard/pma1.mp4
```

- Web/desktop scene: Windows **Win + Alt + R** (Game Bar) or OBS, Chrome at 1920×1080, open https://buildhybridai-e2cc2.web.app.
- Record voice-over separately in a quiet room (phone voice memo is fine), then lay it over the footage.
  Your Urdu commands to Dabba should be recorded live with the app so the reply timing is real.

### Airplane mode trick (proves on-device / offline)
Turn on airplane mode **before** scene 2. The status line and the answer badge change from Cloud to
On-device / Rules. Turn Wi-Fi back on before the cloud scene. This handoff is the single most
important thing for the "Technological implementation" score, so make it visible and say it out loud.

## Script (about 420 words of narration, 2:50)

Narration is what you say over the footage. **On screen** is what to record.
Captions in quotes are the exact Urdu lines to speak to the app; the English subtitle is in brackets.

### 0:00–0:20 · The problem (impact)
**On screen:** `design/submission/video-title.png` (3 s) → photo of a handwritten packing sheet →
the old Excel workbook → the old PowerPoint slide for management (use `docs/diagrams/old-vs-new.svg`).

**Narration:** "In our snack factory, every packing check is written by hand. Someone types the sheets
into Excel, and every week someone builds a PowerPoint for management. It takes days, and mistakes slip
through. PMA replaces that whole chain, and it works even when the factory Wi-Fi does not."

### 0:20–0:50 · Voice on the floor, on device (tech)
**On screen:** login → Today (animated belt) → airplane mode ON → Assistant.
Speak: "Peri Peri ki humidity 45 dal do" [Set Peri Peri humidity to 45] → Dabba reads it back →
"haan" [yes] → saved. Zoom on the engine badge (**On-device** / **Rules**).

**Narration:** "This is Dabba, our voice assistant. Operators speak Urdu, Roman Urdu or English. With the
phone offline, Firebase AI Logic runs Gemini Nano on the device. Dabba reads the value back before saving,
and every answer shows which engine produced it."

### 0:50–1:20 · Cloud handoff and safety (tech)
**On screen:** airplane mode OFF → ask "Aaj meri koi entry miss to nahi hui?" [Did I miss any entry
today?] → missing list. Then say a red value, e.g. "Chips ki temperature 95" → Dabba warns, you correct it.
Optional 5 s: **Live** button, interrupt Dabba mid-sentence.

**Narration:** "Back online, the same request can go to Gemini in the cloud through Firebase AI Logic,
protected by App Check. If the main model is busy, PMA switches to a lighter one automatically. Out-of-range
values are caught on the phone, and Firestore rules check them again on the server, so a tampered client cannot
save impossible numbers."

### 1:20–1:50 · Paper forms read by AI (idea)
**On screen:** Sections → Paper forms → pick the scanned sheet → extraction progress → review grid with
ditto cells highlighted → fix one cell → Save.

**Narration:** "Old paper sheets don't go to waste. PMA reads a handwritten sheet with Firebase AI Logic,
fills the ditto marks, fixes rows written one column off, and shows everything in a review grid. A person
approves before anything is saved."

### 1:50–2:30 · From data to management (impact + idea)
**On screen:** Insights → Build AI dashboard → chart + spoken summary (5 s) → Weekly presentation →
pick last week → slides appear → switch to **اردو** → press **Present** (Dabba narrates 5 s) → **Export** →
PowerPoint opens.

**Narration:** "Managers get live dashboards built by Gemini from totals only, never operator names. And the
weekly PowerPoint that used to take a day is now written by AI in a minute, in English or Urdu. Every number
on a slide is checked against the app's own calculations before it is shown, then exported as a real PowerPoint file."

### 2:30–2:50 · Whole product + close (design)
**On screen:** Chrome desktop (web link) with sidebar and Dabba side panel → quick pan over Today and
Sections → final card with repo link, web link and "MIT licence".

**Narration:** "PMA runs on Android, in Chrome and on iOS, with phone and desktop layouts. Gemini Nano on
the device, Gemini in the cloud, one app for the whole packing floor. The code, the APK and the web demo are linked below."

## Editing checklist
- [ ] Cut dead time (typing, loading) hard. Keep the voice read-back and the engine badge.
- [ ] Add a small label in the corner during each AI moment: **"On-device · Gemini Nano"**, **"Cloud · Gemini"**,
      **"Offline rules"**. Judges skim; labels make the hybrid story obvious.
- [ ] English subtitles for all Urdu speech (burned in, plus an uploaded `.srt` on YouTube).
- [ ] Background music quiet (−25 dB) or none. Voice must be clear.
- [ ] Export 1080p, 30 fps, MP4 (H.264). Check total length ≤ 2:59.
- [ ] Watch it once with sound off: can you still follow it from the captions?
- Free editors: Clipchamp (built into Windows 11), CapCut, DaVinci Resolve.

## YouTube upload
- Title: **PMA: Hybrid AI for the factory floor (Firebase AI Logic, Gemini Nano + Gemini) | #BuildHybridAI**
- Visibility: **Public**. Audience: not made for kids.
- Thumbnail: `design/submission/thumbnail.png`.
- Description:

```
PMA (Packing & Monitoring App) replaces handwritten packing sheets, Excel typing and weekly PowerPoints in a snack factory.
Hybrid AI with Firebase AI Logic: Gemini Nano 4 on device (Android, Chrome), cloud Gemini with automatic fallback, offline Urdu/English rules.
Built for the #BuildHybridAI 2026 hackathon.

Code (MIT): https://github.com/MuhammadTayyabNasir/BuildHybridAI
Web demo: https://buildhybridai-e2cc2.web.app
Android APK: https://github.com/MuhammadTayyabNasir/BuildHybridAI/releases/latest
```

- Upload English subtitles (YouTube Studio → Subtitles → English → upload `.srt` or type them).

## Devpost form checklist
All text is drafted in [`docs/SUBMISSION.md`](SUBMISSION.md).
- [ ] Project name, tagline, thumbnail (`design/submission/thumbnail.png`).
- [ ] Platform: **Android** (main). Mention web and iOS in the description.
- [ ] Description: inspiration, what it does, how Firebase AI Logic is used, challenges, what's next.
- [ ] "Existing app" answers: what existed before (baseline commit `133150f`) and what was built during the period.
- [ ] Built with: Flutter, Dart, Kotlin, Firebase AI Logic, Gemini Nano, Gemini, App Check, Firestore, Authentication, Cloud Functions, Hosting.
- [ ] Links: repo, web demo, APK release, YouTube video.
- [ ] Images: architecture diagram (`docs/diagrams/architecture.svg` exported as PNG) and 3–5 screenshots from `design/ui-handoff/`.
- [ ] Repo is public and shows the license in the About section.
- [ ] Press **Submit** (a draft is not a submission), then check the project page while signed out.

## If something goes wrong while recording
| Problem | Fix |
|---|---|
| Nano not available on the phone | Badge shows **Rules** offline; say "on phones with Gemini Nano 4 this runs on the device". Still shows the hybrid handoff. |
| Cloud slow | Wait; it switches to the lighter model by itself. Cut the waiting in editing. |
| Wi-Fi drops | Use **Try the demo** (local sample data); all screens work. |
| Speech misheard | Tap the text box and type the same sentence; the AI path is identical. |
| AI quota | Each scene uses one or two calls. Rehearse with the rules engine (airplane mode) and use cloud only for the real takes. |
