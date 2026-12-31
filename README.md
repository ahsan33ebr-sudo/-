# MicroBlock (مایکروبلاک)

بلاک‌محتوایی (visual block-based) programming for microcontrollers — a Flutter app plus a pure-Dart code-generation engine. MicroBlock is a Persian/English visual tool in the spirit of Simulink × Scratch: users wire blocks together on a canvas and the engine validates the graph, generates C++/Arduino code for 15+ micro boards, and includes an on-device simulator.

## Repository layout

```
app/                 Flutter application (canvas UI, palette, inspector, code view)
  lib/               Dart source (state, UI, code highlighting, platform helpers)
  assets/            Block / board / example projects (synced from packages/engine)
  android/           Android scaffold (Kotlin 2.4, AGP 9.3.1)
  web/               Web scaffold
packages/engine/     Pure-Dart engine (no Flutter dependency, unit-testable headless)
  lib/src/           Model · graph · validator · IR · C++ code generator
  blocks/ boards/    JSON definitions (single source of truth, one file per block/board)
  test/              Engine unit & phase tests
projects/            Example & smoke-test projects
sync_assets.sh       Copies packages/engine/{blocks,boards} + projects into app/assets
.github/workflows/   CI: engine tests, Android APK, web build
```

## Prerequisites

* [Flutter SDK](https://flutter.dev) ≥ 3.47 (stable) with Dart ≥ 3.14.4
* For Android: JDK 17 and the Android SDK
* Note: `app/android/gradle/wrapper/gradle-wrapper.jar` is a binary artifact. If it is missing,
  regenerate it once with any Gradle ≥ 8:
  `cd app/android && gradle wrapper --gradle-version 9.5.0 --distribution-type all`
  (the CI workflow does this automatically).

## Build & run

```bash
bash sync_assets.sh           # sync block/board/example assets into app/assets
cd app && flutter pub get
flutter run                   # or: flutter run -d chrome
```

## Build deliverables

```bash
cd app
flutter build apk --release   # Android (signed with the debug key for now — see note)
flutter build web --release   # Web (output in app/build/web)
```

> Release note: `app/android/app/build.gradle.kts` signs release builds with the **debug** key so
> the APK installs out of the box. Configure your own `signingConfig` before publishing to the Play Store.

## Tests

```bash
cd packages/engine && dart pub get && dart test   # engine
cd app && flutter test                            # app (widget tests)
```

## CI

Every push to the working branch runs the GitHub Actions workflow (`.github/workflows/build.yml`):

1. **Engine tests** — `dart test` for `packages/engine`
2. **Android APK** — rebuilds the Gradle wrapper, `flutter build apk --release`, uploads the APK as a workflow artifact (`microblock-apk`)
3. **Web build** — `flutter build web --release`, uploads the site as a workflow artifact (`microblock-web`)

## Documentation

* `spec_fa.txt` — original Persian product specification
* `CHANGES_v5.md` — v5 changelog (block optimizer, 23 new blocks, phone UI)
* `STATUS.md` — feature/completeness matrix per block and board
* `packages/engine/STATUS*` — engine implementation status
