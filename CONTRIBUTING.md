# Contributing to PMA

Thanks for helping. PMA is a Flutter app in `flutter_app/`.

## Set up

```bash
cd flutter_app
flutter pub get
flutter run            # Android device (API 26+) or emulator
flutter run -d chrome  # web
```

Firebase setup notes are in [flutter_app/SETUP.md](flutter_app/SETUP.md) and
the iOS steps in [docs/IOS_BUILD.md](docs/IOS_BUILD.md). AI calls need App
Check: register the debug token printed in the console in the Firebase console.

## Before you open a pull request

1. `flutter analyze` reports **No issues found**.
2. `flutter test` passes. Add a test for new logic (see `flutter_app/test/`).
3. For UI changes, run the screenshot walk and attach before/after images:
   `node tools/playwright/screens.mjs http://127.0.0.1:8787 build/screens`
   (serve `build/web` first).
4. Keep the PMA design system (`lib/ui/pma_ui.dart`): `PmaAppBar`,
   `PmaCard`, `GradientHero`, `Pma3d`, `PmaEmpty`, `showPmaOptions`.
5. Every AI answer must be validated before it changes data, and nothing is
   saved without the operator's confirmation (fast mode only skips all-green,
   clearly understood readings).

## Commits and versions

- Small commits with a short imperative subject ("Fix night-shift date").
- Add a line under **Unreleased** in [CHANGELOG.md](CHANGELOG.md).
- Releases follow [Semantic Versioning](https://semver.org): bump `version:` in
  `flutter_app/pubspec.yaml`, move the changelog entries under the new
  version, and tag `vX.Y.Z`.

## Code of conduct

Be kind and constructive; see [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).
