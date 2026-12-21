# MyMuse

A calm, offline-first personal music player for **Android** and **Windows**, built with Flutter. MyMuse plays audio files already stored on your device — no account, no cloud sync, no streaming catalog, and no ads.

## Highlights

- **Local library scanning:** Kotlin MediaStore channel on Android (with folder filtering and album-art caching) and background isolate folder walking with TagLib batch reading on Windows.
- **Persistent playback & controls:** Single queue owner via `audio_service` + `just_audio` + `audio_session`, repeat off / all / one, seek with elapsed & remaining time, interruption/headphone-unplug handling, lock-screen / SMTC media controls.
- **Queue management:** Drag reordering plus accessible Move up, Move down, Remove (with Undo), Play next, Swipe left to queue (with Undo), Save queue as playlist, and Clear queue.
- **Playlists & Liked Songs:** Create, rename (with confirmation before delete), cover images, bulk Add songs dialog, view-only sorting with **Save this order**, manual drag + button reordering, and immutable **Liked Songs**.
- **Song details, Lyrics & About:** App-only metadata edits by default, separate confirmed **Write to audio file**, **Reset to file tags**, plain-text lyrics (with lazy embedded-tag lookup), local artist/album notes, and file technical info.
- **Sound Capsule:** Private on-device stats showing today's minutes, monthly summary, most active day, daily timeline, top 5 tracks (tappable to play), and top 5 artists. Plays count after **30 seconds** of actual listening (or completion of a shorter track); seeking forward never counts.
- **Original warm identity:** Warm espresso dark theme with coral accent (`#FF6B4A`), matching warm cream light theme, offline system typography, rounded artwork cards, and custom waveform app icons.

## Architecture

Four strict layers — screens never touch files or SQLite directly:

1. `lib/ui/` — Phone shell, Windows collapsible-sidebar desktop shell with song table & Queue/Lyrics side panel, dialogs, and accessibility semantics.
2. `lib/controllers/` — `provider` `ChangeNotifier` state managers.
3. `lib/data/` — Drift SQLite database (`tracks`, `track_overrides`, `playlists`, `playlist_items`, `likes`, `notes`, `play_sessions`, `app_state`), in-place rescan merge, moved-file matching, and `PlaySessionTracker`.
4. `lib/services/` & `android/.../MainActivity.kt` — `MyMuseAudioHandler`, `LibraryScannerService`, `TagService`, `ArtworkCache`, and `FolderPickerService`.

## Documentation

- [DECISIONS.md](DECISIONS.md) — Open-decision defaults and scope boundaries
- [SETUP.md](SETUP.md) — Toolchain setup, commands, keyboard shortcuts, and Phase 0 diagnostics
- [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md) — Device QA, signing, installer packaging, and known limitations

## Quick start

```powershell
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test -r expanded

# Android
flutter build apk --release --split-per-abi

# Windows (requires Developer Mode + VS C++ CMake tools)
flutter build windows --release
```
