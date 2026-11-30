# Building PMA for iOS (step by step)

Everything Firebase needs on iOS is already in the repo: the iOS app is
registered in the Firebase project (`app.pma.monitor`),
`ios/Runner/GoogleService-Info.plist` and the iOS entry in
`lib/firebase_options.dart` are committed, the minimum iOS version is 15.5,
and the microphone / speech / camera / photo permission texts are in
`Info.plist`.

On iOS, PMA's AI runs in the cloud through Firebase AI Logic (Gemini), with
the offline rules parser as the fallback. Apple Foundation Models are not
bridged yet. Every other feature works: voice in Urdu and English, read-back,
Live, insights, automations, paper forms and Try the demo.

## Verified in CI

Every change to the Flutter app is built for the iOS Simulator and launched on
an iPhone simulator by GitHub Actions (`.github/workflows/ios.yml`). The run
uploads `Runner.app.zip` (installable in any iOS Simulator or Appetize.io) and a
screen recording. If you build locally with recent Firebase versions, enable
Swift Package Manager first: `flutter config --enable-swift-package-manager`.

## What you need

- A Mac with **Xcode 16 or newer** (command line tools installed:
  `xcode-select --install`).
- **CocoaPods**: `sudo gem install cocoapods` (or `brew install cocoapods`).
- **Flutter 3.41.9 (stable)**. Other 3.41.x versions should work too.
  Check with `flutter --version` and `flutter doctor`.
- An Apple ID. A free account can run the app on your own iPhone for 7 days;
  a paid developer account is only needed for TestFlight.
- An iPhone on iOS 15.5+ with **Developer Mode** on (Settings → Privacy &
  Security → Developer Mode), or the iOS Simulator.

## Steps

```bash
git clone https://github.com/MuhammadTayyabNasir/BuildHybridAI.git
cd BuildHybridAI
git checkout pma-pivot        # or main, once PMA is merged there
cd flutter_app
flutter pub get
cd ios
pod install --repo-update     # first run takes a few minutes
cd ..
open ios/Runner.xcworkspace   # the .xcworkspace, not the .xcodeproj
```

In Xcode:

1. Select **Runner** (blue icon) → target **Runner** → **Signing &
   Capabilities**.
2. Tick **Automatically manage signing** and pick your **Team** (your Apple
   ID; add it in Xcode → Settings → Accounts if it is not listed).
3. If Xcode says the bundle id `app.pma.monitor` is not available to your
   team, change it to something unique such as `com.<yourname>.pma`. The
   app still works, because Firebase is set up from `firebase_options.dart`.
4. Make sure `GoogleService-Info.plist` shows under **Runner** in the file
   list. If it does not, drag `ios/Runner/GoogleService-Info.plist` into the
   Runner group, tick **Copy items if needed** and target **Runner**.
5. Plug in the iPhone, trust the Mac on the phone, and select the phone as
   the run destination.

Then run from the terminal (in `flutter_app/`):

```bash
# Debug build (App Check prints a debug token, see below)
flutter run -d <your-iphone>

# Judge / demo build: AI works without registering a token per phone.
# Ask the PMA author for the token value; never commit it.
flutter run --release -d <your-iphone> --dart-define=APP_CHECK_DEBUG_TOKEN=<token>
```

`flutter devices` lists the device id. On first launch iOS asks you to trust
the developer: Settings → General → VPN & Device Management → your Apple ID →
Trust.

## App Check (needed for AI calls)

Firebase AI Logic rejects calls that do not pass App Check.

- **With the shared token** (`--dart-define=APP_CHECK_DEBUG_TOKEN=...`): the
  PMA author has registered it in the Firebase console, so AI works right away.
- **Plain debug build**: the Xcode console prints a line like
  `Firebase App Check Debug Token: XXXXXXXX-...`. Send it to the PMA author,
  who adds it in Firebase console → App Check → Apps → PMA (iOS) → ⋮ →
  **Manage debug tokens**.

Without App Check the app still opens, Try the demo works, and the offline
rules answer commands; only the cloud AI answers fail.

## Quick test on the phone

1. Login screen → **Try the demo (no login)**.
2. **Assistant** tab → tap the mic, allow microphone and speech recognition,
   and say *"Peri Peri ki humidity 45 dal do"* → read-back → **Save**.
3. Ask *"why does high humidity make chips soggy?"* → answer with the
   **Cloud** badge (needs App Check, see above).
4. **Live** → talk in English or Urdu (needs internet).
5. Urdu speech output needs an Urdu voice: Settings → Accessibility → Spoken
   Content → Voices → Urdu. Without it, replies are spoken in English and the
   Urdu text stays on screen.

## Recording for the demo video

Use the iPhone's Screen Recording (Control Centre) with the microphone on, or
QuickTime on the Mac (File → New Movie Recording → choose the iPhone).

## Sharing the iOS build with judges (there is no "APK" for iPhone)

An iPhone cannot install an app from a download link the way Android installs
an APK. Apple only allows these routes:

| Route | What it needs | Judge experience | Fits before the deadline? |
|---|---|---|---|
| **TestFlight public link** | Paid Apple Developer Program ($99/year), an app record in App Store Connect, Xcode → Product → Archive → upload, then **Beta App Review** for external testers (often a few hours, sometimes 1–2 days) | Install TestFlight, open the link, tap Install | Only if the account already exists and review is quick |
| TestFlight internal testers | Same paid account; each tester added as an App Store Connect user (up to 100), no review | Invitation email → TestFlight | Not practical for unknown judges |
| Ad Hoc build (.ipa) | Paid account; every judge's iPhone UDID registered before building | Install through a link or Apple Configurator | No: needs judges' device IDs |
| Free Apple ID | Nothing extra | Runs only on the builder's own iPhone, expires after 7 days | Yes, for recording the demo only |

**For this hackathon:** judges test the **Android APK** and the **web app**
(the web app also works in Safari and Chrome on iPhone). Your friend builds
with a free or paid Apple ID, records a 10–15 second clip of PMA running on
the iPhone for the video, and sends you screenshots. If your friend already
has a paid developer account, a TestFlight public link can be added to the
Devpost page later; do not make the submission wait for Apple's review.

TestFlight steps, if a paid account is available:
1. In Xcode, set **Signing & Capabilities → Team** to the paid team and keep
   the bundle id `app.pma.monitor` (or change it to one the team owns and
   register that id as a new iOS app in Firebase).
2. In App Store Connect, **My Apps → + → New App** with the same bundle id.
3. `flutter build ipa --release --dart-define=APP_CHECK_DEBUG_TOKEN=<token>`
   (from `flutter_app/`), then open `build/ios/archive/Runner.xcarchive` in
   Xcode → **Distribute App → App Store Connect → Upload**.
4. App Store Connect → **TestFlight** → add the build to an **External
   testing** group → fill in the test information → submit for review.
5. When approved, turn on **Public link** and share it.

## Troubleshooting

| Problem | Fix |
|---|---|
| `pod install` fails with a minimum deployment target error | The Podfile already sets iOS 15.5; run `pod repo update` then `pod install` again. |
| `CocoaPods could not find compatible versions` | `cd ios && rm -rf Pods Podfile.lock && pod install --repo-update` |
| `Generated.xcconfig must exist` | Run `flutter pub get` in `flutter_app/` first. |
| Signing error "No profiles for app.pma.monitor" | Pick your Team, or change the bundle id (step 3). |
| Crash when tapping the mic | Check the permission texts are in `ios/Runner/Info.plist` (they are in the repo) and allow the prompts. |
| AI answers "Rules" only | The phone is offline or App Check failed; see the App Check section. |
