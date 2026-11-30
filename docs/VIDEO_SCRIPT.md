# PMA demo video: shot-by-shot script (2:55)

Read this top to bottom while recording. Every shot says **which device**,
**which screen**, **what to tap**, **exactly what to say**, and the **caption**
to add in editing. Spoken English is about 400 words, a calm pace for 2:55.

Setup, checklists, YouTube and Devpost steps: [VIDEO_GUIDE.md](VIDEO_GUIDE.md).

## Which device to use

| Use | Why |
|---|---|
| **Android phone (main, about 2:20 of the video)** | PMA is built for the factory floor, it is the platform you submit, and on-device AI, voice and offline mode only make sense on a phone. Also counts toward the "best Android app" prize. |
| **Laptop, Chrome (one 15-second shot)** | Shows that the same app runs on the web with a desktop layout. |
| Not the web on a phone | Slower first load and no extra story. |

**How to record the phone:** mirror it to the laptop and record the laptop
screen, so phone and web footage look the same and you can talk into the
laptop mic.
- Best: [scrcpy](https://github.com/Genymobile/scrcpy) (free). Run `scrcpy --record pma_phone.mp4`. The phone appears in a window and is recorded at full quality.
- Simplest: the phone's own screen recorder (Quick settings → Screen recorder → **Media + mic**), then copy the files to the laptop.
- Laptop shot: **Win + Alt + R** (Xbox Game Bar), or OBS.

**Before you press record**
1. Install `PMA-1.0.2-arm64.apk` from the [v1.0.2 release](https://github.com/MuhammadTayyabNasir/BuildHybridAI/releases/tag/v1.0.2).
2. On the phone, open PMA → **Try the demo, no login** (three weeks of sample data, so every chart and slide has content) → **Skip tour**.
3. **Do Not Disturb** on, brightness up, screen timeout 10 min.
4. On the laptop, open https://buildhybridai-e2cc2.web.app in Chrome **5 minutes before** and tap **Try the demo**, so it is already loaded when you film it.
5. Have one scanned sheet image on the phone (a page from the old PDFs, cropped so no names show).
6. Rehearse once with **airplane mode on** (no AI quota used), then film the real takes.

You can film the shots in any order and in separate takes, then join them.
Shots 3, 5, 6 and 7 use cloud AI (one call each), so a full take uses about 4 calls.

---

## Shot 1 · 0:00–0:15 · The problem
**Device:** none (images in the editor)
**Show:** `design/submission/video-title.png` (3 s) → a photo of a handwritten
packing sheet (2 s) → `docs/diagrams/old-vs-new.png`, top row (OLD) (5 s).

**Say:**
> "In our snack factory, every packing check is written by hand. Then someone
> types the sheets into Excel, and every week someone builds a PowerPoint for
> management. It takes days, and mistakes slip through."

**Caption:** *Paper → Excel → PowerPoint: days of manual work*

## Shot 2 · 0:15–0:25 · Meet PMA
**Device:** phone · **Screen:** Today (the animated belt at the top)
**Do:** start on Today, scroll down slowly once.

**Say:**
> "PMA replaces that whole chain. It's one app for the packing floor, and it
> keeps working when the factory Wi-Fi doesn't."

**Caption:** *PMA · Packing & Monitoring App*

## Shot 3 · 0:25–0:55 · Voice on the floor, offline
**Device:** phone · **Screen:** Assistant tab
**Do:**
1. Swipe down and turn **airplane mode ON** (keep it in frame for 1 s).
2. Tap **Assistant**. Tap the mic and say in Urdu:
   *"Peri Peri ki humidity 45 dal do"*
3. Dabba reads it back. Say *"haan"*. Saved.
4. Zoom in on the small engine badge under the reply (it says **Rules** offline,
   or **On-device** on a phone with Gemini Nano 4).

**Say (over the shot, after your Urdu command):**
> "This is Dabba, our voice assistant. Operators speak Urdu, Roman Urdu or
> English. Right now the phone is offline. On phones with Gemini Nano 4,
> Firebase AI Logic runs the model on the device itself; otherwise a built-in
> Urdu parser takes over. Dabba reads the value back before saving, and every
> answer shows which engine produced it."

**Captions:**
- *"Peri Peri ki humidity 45 dal do" = Set Peri Peri humidity to 45* (subtitle)
- *"haan" = yes* (subtitle)
- *Offline · on-device* (corner label)

## Shot 4 · 0:55–1:20 · Back online: cloud handoff and safety
**Device:** phone · **Screen:** Assistant
**Do:**
1. Turn **airplane mode OFF**. Wait for the status line to show cloud ready.
2. Say: *"Aaj meri koi entry miss to nahi hui?"* → the list of missing readings.
3. Say a red value: *"Chips ki temperature 95"* → Dabba warns it is out of range.
4. Optional (5 s): tap **Live** and interrupt Dabba mid-sentence.

**Say:**
> "Back online, the same request goes to Gemini in the cloud through Firebase
> AI Logic, protected by App Check. If the main model is busy, PMA switches to
> a lighter one automatically. Impossible values are stopped on the phone, and
> our Firestore rules check them again on the server, so even a tampered
> client can't save bad data."

**Captions:**
- *"Did I miss any entry today?"* (subtitle)
- *Cloud · Gemini via Firebase AI Logic* (corner label)

## Shot 5 · 1:20–1:50 · Old paper sheets, read by AI
**Device:** phone · **Screen:** Today → **Scan paper forms**
**Do:**
1. On Today, tap **Scan paper forms** → **Gallery** → pick the scanned sheet.
2. While it reads ("Reading page…"), keep talking.
3. **Review extracted rows**: point at a highlighted ditto cell, fix one cell, tap **Save**.

**Say:**
> "Years of paper sheets don't go to waste. PMA reads a handwritten sheet with
> Firebase AI Logic. It fills in the ditto marks, fixes rows written one column
> off, and puts everything in a review grid. A person approves before anything
> is saved."

**Caption:** *Handwritten sheet → reviewed digital entries*

## Shot 6 · 1:50–2:10 · Live insights
**Device:** phone · **Screen:** Insights tab
**Do:** tap **Insights** → **Build AI dashboard** → let the charts appear and
Dabba speak for about 3 seconds.

**Say:**
> "Managers get live dashboards built by Gemini. The cloud only sees totals and
> averages, never operator names."

**Caption:** *AI dashboard from name-free totals*

## Shot 7 · 2:10–2:35 · The weekly report, in a minute
**Device:** phone · **Screen:** Insights → **Weekly presentation**
**Do:**
1. Tap **Weekly presentation**, pick last week. Slides appear.
2. Switch the language to **اردو** and swipe one slide.
3. Tap **Present** (Dabba narrates for 3 s), then **Stop**.
4. Tap **Export**. Show the PowerPoint file being shared or opened.

**Say:**
> "And the weekly PowerPoint that used to take a day is now written by AI in a
> minute, in English or Urdu. Every number on a slide is checked against the
> app's own calculations, then it's exported as a real PowerPoint file."

**Caption:** *AI-written weekly review · numbers verified · PPTX export*

## Shot 8 · 2:35–2:50 · Same app on the web
**Device:** laptop · **Screen:** Chrome, https://buildhybridai-e2cc2.web.app (already loaded, demo mode)
**Do:** show the sidebar → click **Sections** → click **Need help?** (Dabba's side panel opens) → close it.

**Say:**
> "PMA also runs in Chrome with a desktop layout, and on iOS. Gemini Nano on
> the device, Gemini in the cloud: one app for the whole packing floor."

**Caption:** *Android · Chrome · iOS*

## Shot 9 · 2:50–2:55 · End card
**Device:** none (image in the editor)
**Show:** `docs/diagrams/architecture.png` for 2 s, then a plain card with:
- github.com/MuhammadTayyabNasir/BuildHybridAI (MIT)
- buildhybridai-e2cc2.web.app
- Built with Firebase AI Logic · #BuildHybridAI

**Say:**
> "The code, the app and the web demo are linked below. Thanks for watching."

---

## Timing check

| Shot | Time | Length |
|---|---|---|
| 1 Problem | 0:00 | 15 s |
| 2 Meet PMA | 0:15 | 10 s |
| 3 Voice offline | 0:25 | 30 s |
| 4 Cloud + safety | 0:55 | 25 s |
| 5 Paper sheets | 1:20 | 30 s |
| 6 Insights | 1:50 | 20 s |
| 7 Weekly report | 2:10 | 25 s |
| 8 Web | 2:35 | 15 s |
| 9 End card | 2:50 | 5 s |
| **Total** | | **2:55** |

If you run long, cut in this order: the Live interruption in shot 4, the Urdu
slide swipe in shot 7, then shot 2 down to 5 s. Keep shots 3 and 4: the
offline-to-cloud handoff is what the judges score most.

## If something goes wrong while filming
| Problem | What to do |
|---|---|
| Speech is misheard | Type the same sentence in the text box; the AI path is the same. |
| Cloud answer is slow | Keep talking; cut the wait in editing. |
| Paper-form reading takes long | Film it, then speed up that part 4× in the editor. |
| Wi-Fi drops | Demo mode works offline; redo only the cloud shots later. |
| You stumble on a line | Pause 2 seconds and say the sentence again; cut the bad take in editing. |
