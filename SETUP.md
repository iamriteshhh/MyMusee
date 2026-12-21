# MyMuse — Setup, Testing & Verification Guide

MyMuse is an offline, local-only music player built with Flutter for **Android** and **Windows**. No account, cloud service, or online catalog is required.

See [DECISIONS.md](DECISIONS.md) for the recorded open-decision defaults and architecture summary.

## Toolchain installed on this machine

- **Flutter:** `3.50.3` stable (`D:\src\flutter`, Dart `3.14.3`)
- **JDK:** Temurin `17.0.21.1+2` (`D:\Tools\jdk17\jdk-17.0.21.1+2`)
- **Android SDK:** `D:\Android\Sdk` (`platform-tools`, `platforms/android-34`, `platforms/android-35`, `platforms/android-36`, `build-tools/35.0.0`, `build-tools/36.0.0`, `ndk/28.2.13676358`, `cmake/3.22.1`)
- **Gradle/Kotlin note:** `android/gradle.properties` sets `kotlin.incremental=false` to avoid Kotlin `2.4.20` BuildTools API incremental cache closing failures on Windows.
- **Note on `flutter_taglib`:** `flutter_taglib 1.7.0` builds cleanly today with `android.builtInKotlin=false` in the Flutter template, though Flutter warns it still applies the Kotlin Gradle Plugin (KGP). Check for plugin updates before upgrading to future Flutter releases that enforce Built-in Kotlin.
- **CMake / Ninja:** `D:\Tools\cmake\cmake-3.31.6-windows-x86_64\bin` and `D:\Tools\ninja`
- **Visual Studio 2022 Community (`17.14.46`):** `VC.Tools.x86.x64` (`14.44.35207`) and Windows SDK `10.0.26100.0` are installed.

## One-time Windows settings needed before running Windows builds

1. **Enable Windows Developer Mode** (required by Flutter to symlink plugins):
   - Open Settings via `start ms-settings:developers` and toggle **Developer Mode** ON.
2. **Install C++ CMake tools for Windows in Visual Studio Installer**:
   - Open **Visual Studio Installer** → **Modify** on *Visual Studio Community 2022* → under **Desktop development with C++**, ensure **C++ CMake tools for Windows** is checked and install it.
3. Restart your terminal/IDE so updated user environment variables (`JAVA_HOME`, `ANDROID_HOME`, `ANDROID_SDK_ROOT`, and `PATH`) take effect.

> Note: `flutter doctor` also notes a duplicate `adb.exe` at `C:\Users\victus\AppData\Local\Android\platform-tools\adb.exe` alongside `D:\Android\Sdk\platform-tools\adb.exe`. Remove the older copy from `PATH` only if you see `adb` device-detection conflicts.

## Common commands

```powershell
# Resolve packages
flutter pub get

# Regenerate Drift SQLite code after editing lib/data/app_database.dart
dart run build_runner build --delete-conflicting-outputs

# Static analysis & automated tests
flutter analyze
flutter test -r expanded

# Build Windows desktop app (after enabling Developer Mode + VS CMake tools)
flutter build windows --debug
flutter run -d windows

# Build Android debug APK / install to connected USB phone
flutter build apk --debug
flutter run -d <android-device-id>
```

## Windows keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| `Space` | Play / Pause (outside text fields) |
| `Ctrl + →` | Next track |
| `Ctrl + ←` | Previous track |
| `Q` | Toggle Queue side panel |
| `L` | Toggle Lyrics side panel |
| `R` | Cycle repeat mode (`off` → `all` → `one`) |
| `Ctrl + F` | Jump to Search and focus input |

## Phase 0 & device verification checklist

Open **Settings → Phase 0 Diagnostics** in the app on both devices to verify:

- [ ] **TagLib read test:** Pick an MP3, M4A, FLAC (including non-English tags), WAV, and OGG file; confirm title, artist, album, duration, cover art, and embedded lyrics read properly.
- [ ] **Playback & background audio:** Press **Test play & media keys**; lock the Android screen or minimize the Windows window and verify continuous playback.
- [ ] **System media controls:** Verify lock-screen / notification buttons on Android and SMTC overlay / hardware media keys on Windows (`audio_service_win`; fallback candidate if unreliable: `smtc_windows`).
- [ ] **Explicit tag write:** Edit a test copy's metadata in **Song details** and confirm **Write to audio file** modifies the file only after confirmation (on Android, approve the Scoped Storage prompt).
- [ ] **Real-device edge cases:** Headphones unplugged (auto-pause), incoming call (pause/resume), denied/revoked audio permission, deleted/missing file (greyed out + skipped + Locate/Remove), corrupt file (named error message + skip), Bluetooth buttons, narrow Windows resize (auto-collapsing sidebar), keyboard-only navigation, TalkBack & Narrator screen readers.

## Current known limitations & out of scope

- **Shuffle** is intentionally excluded in this release.
- **No online services:** no streaming, catalog search, downloads/Snaptube, cloud sync, accounts, online biographies, or synced lyrics.
- **Android tag writing** depends on per-file Scoped Storage permission granted by the user; if denied, edits remain safely stored in MyMuse's local database.
- **Android folder access** uses MediaStore plus optional folder filters configured in Settings.
- **Phone battery managers** on some Android OEMs may suspend background playback unless battery optimization is disabled for MyMuse.
