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

## Troubleshooting

| Problem | Fix |
|---|---|
| `pod install` fails with a minimum deployment target error | The Podfile already sets iOS 15.5; run `pod repo update` then `pod install` again. |
| `CocoaPods could not find compatible versions` | `cd ios && rm -rf Pods Podfile.lock && pod install --repo-update` |
| `Generated.xcconfig must exist` | Run `flutter pub get` in `flutter_app/` first. |
| Signing error "No profiles for app.pma.monitor" | Pick your Team, or change the bundle id (step 3). |
| Crash when tapping the mic | Check the permission texts are in `ios/Runner/Info.plist` (they are in the repo) and allow the prompts. |
| AI answers "Rules" only | The phone is offline or App Check failed; see the App Check section. |
