# MyMuse — Architectural & Product Decisions

Recorded from [MyMuse — Implementation Plan.md](MyMuse%20%E2%80%94%20Implementation%20Plan.md) and [MyMuse-Product-Brief.md](MyMuse-Product-Brief.md) on 21 December 2026.

## Product defaults (open decisions kept as proposed)

1. **Song edits** save to the local app database (`track_overrides`) only. Writing tags/artwork into the underlying audio file is a separate, explicitly confirmed action.
2. **Playlist sorting** changes the current view only. A **Save this order** action commits the displayed order permanently. Drag-and-drop reordering is enabled only in manual order view.
3. **Swipe left** on a song row adds it to the end of the queue and shows an Undo snackbar. The row menu and Windows context menu also provide **Play next** and **Add to queue**.
4. **A play** counts once the listener accumulates **30 seconds** of actual playback on the track, or finishes a track shorter than 30 seconds. Seeking forward does not count as listened time.
5. **Listening minutes** reflect actual playback duration grouped by local calendar date (`YYYY-MM-DD`).
6. **Liked Songs** is a built-in playlist that cannot be renamed or deleted.
7. **Sound Capsule** lives in **Library** on phones and in the left **sidebar** on Windows.
8. **Shuffle** is intentionally excluded from this release.

## Scope & privacy boundaries

- Platforms: **Android** and **Windows** only.
- Offline-only, local files only, no account, no online catalog, no cloud sync, no downloading/Snaptube, no online biographies, no synced lyrics in this release.
- All listening statistics start from installation and stay strictly on-device.

## Architecture (4 layers)

1. **Screens / Widgets** (`lib/ui/`) — presentation, keyboard shortcuts, accessibility semantics, responsive phone/desktop shells. Never touch files or SQLite directly.
2. **Controllers** (`lib/controllers/`) — `ChangeNotifier` state managers via `provider` (`LibraryController`, `PlaybackController`, `PlaylistController`, `StatsController`, `SettingsController`, `ThemeController`).
3. **Repositories** (`lib/data/`) — Drift SQLite database (`app_database.dart`), tables (`tracks`, `track_overrides`, `playlists`, `playlist_items`, `likes`, `notes`, `play_sessions`, `app_state`), and rescan merge logic.
4. **Platform Services** (`lib/services/`) — `MyMuseAudioHandler` (single owner of the queue via `audio_service` + `just_audio`), `LibraryScannerService` (Android Kotlin MediaStore `MethodChannel` + Windows background isolate folder walk), `TagService` (`flutter_taglib` with graceful fallback), `FolderPickerService` (`file_picker`).

## Visual identity

- Original warm dark theme (`#141110` canvas, `#1D1816` surface, `#28211E` elevated card, `#FF6B4A` coral accent) and matching warm light theme (`#FAF7F4` canvas, `#F2ECE6` surface, `#FFFFFF` card, `#D94A2B` accessible coral accent).
- Offline-first typography (no runtime Google Fonts downloads).
- Rounded artwork cards and distinctive warm tonal hierarchy — no Spotify green, icons, or layout clones.
