# MyMuse: where to pick up

Last session: 23 December 2026. Work was done on Windows; no Android phone or emulator was available.

## State

- `flutter analyze` reports no issues and all 42 tests pass.
- The Windows release build works with Visual Studio 2026.
- The real Windows app was started twice with 7 test files (MP3, M4A, FLAC, WAV, OGG, a file with a Hindi name, a broken MP3). Scanning, tags, restoring the last song, playback and closing worked.
- **Nothing from this session has been built or run on Android.** This includes a change in `MainActivity.kt`.

## Fixed

Playback
- Next and auto-advance no longer stop working on Android after pressing Next while paused (covered by tests with a simulated player only).
- A file that Windows cannot play is reported and skipped. It used to stall the queue. See `lib/services/windows_audio_platform.dart`.
- A broken first song no longer blocks every song after it on Windows.
- Closing the Windows app no longer crashes. The cause is in `audio_service_win` 0.1.0; `windows/runner/flutter_window.cpp` ends the process before the faulty cleanup runs.
- Previous wraps to the end of the queue only with repeat all. Ducking restores the volume the user chose.

Library, statistics and playlists
- One unreadable folder no longer hides the rest of a scan.
- A rescan gives files marked as unplayable another chance.
- Placeholder text such as "Unknown artist" is never written into files.
- Every play counts once, including with repeat one.
- The playback position is saved while playing. Restoring the last song no longer replaces one the user already started.

Interface
- Small windows, landscape phones and the system back button work.
- Denied audio permission offers a button that opens the Android settings.

## Next steps

1. **Android build:** run `flutter build apk --debug`. `SETUP.md` lists the NDK and CMake versions; a new machine downloads them. Do not run it next to a Windows build: Gradle may use 8 GB of memory.
2. **Android phone:** test playback with the screen locked, headset buttons, a phone call, denied permission and the "Open settings" button.
3. **Windows by hand:** test media keys and the system media overlay, the folder picker, editing tags, and a library of 2,000 or more songs.
4. **Rare Windows fault, not explained:** early test runs had one crash in `Windows.Media.dll` and one hang when pressing Next while paused. Later runs with several hundred song changes did not show it again, but they did not repeat the paused case.
5. **Database location:** `mymuse_library.sqlite` is stored in Documents. If OneDrive syncs that folder, it also uploads the database, and syncing a file in use can damage it. Moving it to the app data folder needs a migration for existing users.
6. **Release:** create a release signing key (the owner's decision; see `RELEASE_CHECKLIST.md`), then build the APKs and the Windows installer. The downloads on the website were not updated and do not contain these fixes. APKs signed with a different key cannot update an installed app.

## Useful to know

- `test/fake_audio_platform.dart` simulates the native player for the playback tests.
- `just_audio` ignores errors on the player's event stream, so keep `WindowsAudioPlatform` until `just_audio_windows` reports errors as events.
- Do not call `ServicesBinding.exitApplication` on Windows. It skips the safe close path and crashes.
