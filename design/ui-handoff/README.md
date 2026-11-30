# PMA UI hand-off

Screens of PMA v1.0.1 for UI/UX review, captured on 29 Nov 2026.

| Folder | What | Size |
|---|---|---|
| [`android/`](android/) | Real phone (Samsung Galaxy A12, Android), release build, real account | 23 screens, 720×1600 |
| [`web-phone/`](web-phone/) | Chrome web build at phone width, demo mode | 11 screens, 390×844 |
| [`web-desktop/`](web-desktop/) | Chrome web build at desktop width (sidebar layout), demo mode | 12 screens, 1440×900 |

## Try it yourself

| | Link |
|---|---|
| Web app (no install) | https://buildhybridai-e2cc2.web.app (tap **Try the demo, no login**) |
| Android APK | https://github.com/MuhammadTayyabNasir/BuildHybridAI/releases/latest (`PMA-1.0.1-arm64.apk` for modern phones, `PMA-1.0.1-universal.apk` for any phone) |
| Source | https://github.com/MuhammadTayyabNasir/BuildHybridAI |

## Design notes

- **Brand:** ember `#E8431F` (primary), flame `#FF6A3D` (light), `#AC1900` (dark); ink `#1C1A1F`; warm off-white background; Poppins (Google Fonts). Tokens live in `flutter_app/lib/core/constants/app_colors.dart`.
- **Mascot:** Dabba, the cardboard-box assistant. It tours each page on first start and explains
  the current page on request (bottom sheet on phones, right side panel on desktop).
- **Navigation:** pill bottom bar on phones (Today, Assistant, Insights, Sections); persistent
  sidebar on desktop (248 px, 92 px compact) with pages opening beside it.
- **Languages:** English and Urdu (RTL text in the assistant and the Urdu presentation).
- **3D illustrations** for sections and empty states are in `flutter_app/assets/images/3d/`;
  the app icon source is in `design/generated/`.
- Submission art: `design/submission/thumbnail.png`, `design/submission/video-title.png`.
- Diagrams: [`docs/diagrams/`](../../docs/diagrams/) (architecture, hybrid voice flow, old vs new).

## Screen list (Android)

01 login · 02 create account · 03 Today · 04 Today scrolled · 05 Dabba explains · 06 assistant ·
07 reading saved · 08 AI status details · 09 Insights · 10 weekly presentation · 11 presentation in Urdu ·
12 Urdu speaker notes · 13 sections · 14 admin menu · 15 quick reading · 16 section chips ·
17 temperature & humidity · 18–19 settings · 20 automations · 21 paper forms · 22 analytics · 23 account menu.

Screenshots in `web-*` were captured automatically with
`flutter_app/tools/playwright/handoff.mjs` against the release web build.
