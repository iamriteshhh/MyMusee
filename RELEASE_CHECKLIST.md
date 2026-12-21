# MyMuse — Release Checklist & Known Limitations

## Automated verification (completed)

- `dart run build_runner build --delete-conflicting-outputs` — Drift database code generated cleanly.
- `flutter analyze` — 0 errors, 0 warnings, 0 infos.
- `flutter test -r expanded` — Play counting (30s / short track / seek exclusion / pause), sorting, repeat modes, Unicode & `%` path parsing, Drift schema & rescan merging, moved-file matching, playlist order persistence, Sound Capsule top 5 / today / most active day, notes CRUD, and UI widget tests.
- Android debug APK & release split-per-ABI build verified.

## Phase 0 & 7 manual verification on real devices

Complete before shipping to end users:

- [ ] **Windows build & SMTC:** Enable Developer Mode (`start ms-settings:developers`) and install *C++ CMake tools for Windows* in Visual Studio Installer, then run `flutter run -d windows` and test `audio_service_win` media keys/SMTC overlay (fallback: `smtc_windows`).
- [ ] **Android real phone:** Connect via USB, run `flutter run -d <device>`, and run **Settings → Phase 0 Diagnostics** across MP3, M4A, FLAC (Unicode tags), WAV, OGG, and a corrupt file.
- [ ] **Background playback:** Lock screen on Android, minimize window on Windows; test Bluetooth headset buttons, headphones unplugged (auto-pause), and incoming phone call interruption/resume.
- [ ] **Permissions & missing files:** Deny/revoke Android audio permission, verify clear explanation & re-grant flow; delete a tracked song on disk and verify greyed-out row, skip during playback, Locate, and Remove.
- [ ] **Accessibility:** Walk core flows with **TalkBack** (Android) and **Narrator + keyboard only** (Windows), plus narrow window resize.
- [ ] **Large library:** Scan a folder of 2,000+ tracks and verify UI remains responsive, progress count updates, and cancel stops cleanly without marking unseen tracks missing.

## Phase 8 release packaging

### Android release signing
Currently `android/app/build.gradle.kts` signs release builds with debug keys so CI/local release verification runs out of the box. Before distributing externally:
1. Generate a private upload keystore with `keytool -genkey -v -keystore mymuse-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias mymuse`.
2. Add `android/key.properties` (keep out of Git!) and wire `signingConfigs.create("release")` in `android/app/build.gradle.kts`.
3. Build slim APKs with `flutter build apk --release --split-per-abi` (or `flutter build appbundle --release`).

### Windows installer
1. Build release output: `flutter build windows --release`.
2. Install [Inno Setup 6](https://jrsoftware.org/isinfo.php).
3. Compile [windows/installer/mymuse.iss](windows/installer/mymuse.iss): `iscc windows\installer\mymuse.iss` → outputs `build\installer\MyMuse-Setup-1.0.0-x64.exe` (per-user install, no admin required).
4. Test clean install on a second Windows laptop without Flutter installed.

## Known limitations & out of scope

- **Platforms:** Android and Windows only (no iOS or macOS).
- **No shuffle** in this release (excluded per plan).
- **No online services:** no streaming, catalog search, downloads/Snaptube, cloud sync, accounts, online biographies, or synced lyrics.
- **Android tag writing** requires user permission per protected file under Scoped Storage; if denied or unsupported, edits stay safely saved in MyMuse's local database.
- **Android folder access** starts from MediaStore plus user-selected folder filters in Settings.
- **OEM battery managers** on some Android phones may stop background audio unless MyMuse is set to unrestricted battery usage.
- **`flutter_taglib` Gradle plugin:** `1.7.0` still applies the legacy Kotlin Gradle Plugin; keep `android.builtInKotlin=false` until an upstream Built-in Kotlin release is available.
