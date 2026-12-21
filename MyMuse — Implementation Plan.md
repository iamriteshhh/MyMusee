# MyMuse — Implementation Plan

Based on the MyMuse Product Brief · 21 December 2026

## Summary and stack

Build one Flutter app for Android and Windows, offline, with no account. Flutter gives a single codebase, and Dart will feel familiar to anyone who knows some Java. The stack is a recommendation, since the brief names none.

| Need | Choice | Note |
| --- | --- | --- |
| Playback | `just_audio` + `just_audio_windows` | Windows needs an extra backend; `just_audio_media_kit` is the fallback |
| Background and system controls | `audio_service` + `audio_service_win` | The Windows add-on is at an early version; test it first |
| Tags and artwork | `flutter_taglib` | Reads and writes on both platforms |
| Database | `drift` (SQLite) | Typed queries and migrations |
| State | `provider` | Simple enough to debug |
| Android library scan | Small Kotlin channel to MediaStore | Avoids relying on an old query plugin |
| Windows library scan | Folder picker + recursive file walk | Scan off the UI thread |

Package choices are based on their listings, not on a test build. Phase 0 proves them.

## Decisions the brief leaves open

These are proposed defaults. Change any before building.

- **Song edits** are saved in the app database only. Writing into the audio file is a separate, confirmed action.
- **Playlist sorting** changes the view only. A “Save this order” action makes it permanent. Dragging is enabled only in the manual order view.
- **Swipe left** adds to the end of the queue and shows Undo. The menu also offers “Play next”.
- **A play** counts after 30 seconds of listening, or at the end of a shorter track. Seeking forward does not count as listening.
- **Listening minutes** are time actually played, grouped by local date.
- **Liked Songs** cannot be renamed or deleted.
- **Sound Capsule** sits in the Library on phones and in the sidebar on Windows.
- **Shuffle** is not in the brief, so it is left out of this release.

## Design specification

### Screens

| Screen | Contents |
| --- | --- |
| First run | Why access is needed, choose music, scan progress |
| Library | Songs, albums, artists, sorting, Liked Songs, Sound Capsule |
| Search | Title, artist and album results |
| Playlists and playlist detail | Create, rename, delete, image, sort, reorder |
| Now Playing | Artwork, seek bar, elapsed and remaining time, controls, like, repeat |
| Queue | Current track, upcoming tracks, reorder, remove |
| Lyrics | Read, add, edit plain text |
| Song details and About | Edit metadata; show artist and album notes only if present or user-written |
| Sound Capsule | Daily minutes, monthly summary, top five tracks and artists |
| Settings | Folders, rescan, access status |

**Phone:** bottom navigation (Library, Search, Playlists) with a mini-player above it. Tapping the mini-player opens Now Playing.

**Windows:** left sidebar, main content, bottom playback bar, and a right panel for queue or lyrics. The sidebar collapses in narrow windows. The song table shows title, artist, album, date added and duration.

**Visual identity:** an original look, for example a warm dark theme with a coral accent, a matching light theme, and rounded artwork cards. No Spotify colours, icons or layouts.

### Key states

- Empty library: explain and offer “Choose music”.
- Scanning: show a running count; the app stays usable and the scan can be cancelled.
- Access denied or revoked: explain and offer to grant again.
- Missing file: grey the track, skip it during playback, keep it in playlists, offer to locate or remove.
- Unsupported file: name the file, show a message, move to the next track.
- No lyrics, artwork or stats: show a placeholder and an add action where relevant. Stats explain they start from installation.

### Main flows

1. First run: explain, grant access or pick folders, scan, open Library.
2. Play: tap a song, the visible list becomes the queue, mini-player appears.
3. Queue: swipe left, use the row menu, or right-click or press a shortcut on Windows.
4. Edit: open Song details, change fields, save in app; optionally write to file and confirm.

## Architecture and data

Use four layers: screens, controllers, repositories, and platform services. Screens never touch files or the database directly. One playback handler owns the queue, so a rescan cannot interrupt the music.

| Table | Holds |
| --- | --- |
| `tracks` | Source URI, size, modified time, tags, duration, date added, missing flag |
| `track_overrides` | User-edited title, artist, album, artwork, lyrics |
| `playlists`, `playlist_items` | Name, image, order, date added |
| `likes` | Liked track and date |
| `notes` | User-written artist and album descriptions |
| `play_sessions` | Track, start time, seconds listened, counted flag |
| `app_state` | Queue, position, repeat mode, folders |

Rescanning updates rows in place and never deletes user data. If a file moves, match it by size, duration and tags, and ask the user when the match is uncertain.

## Build phases

Finish and test each phase on both platforms before starting the next.

| Phase | Work | Done when |
| --- | --- | --- |
| 0. Proof of concept | Play one local file; background audio; media keys; read and write a tag | Works on a real Android phone and a Windows laptop |
| 1. Library | Project setup, database, permissions, scan, list, search, sort | A large folder scans without freezing and survives restart |
| 2. Playback | Mini-player, Now Playing, seek, repeat, lock-screen and keyboard controls | Audio continues with the screen off or window minimised |
| 3. Queue | Reorder, remove, swipe, context menu | Every gesture has a visible and keyboard alternative |
| 4. Playlists | CRUD, images, sorting, Liked Songs | Order and likes survive restart and rescan |
| 5. Details | Metadata edits, lyrics, About, optional tag writing | Files change only after confirmation |
| 6. Sound Capsule | Session tracking and summaries | Play-count rule passes tests |
| 7. Polish | Themes, resizing, shortcuts, screen readers, error states | Accessibility checks pass with TalkBack and Narrator |
| 8. Release | APK, Windows installer, setup guide, limitations | Clean install works on another device |

## Testing

- **Automated:** play counting, sorting, queue operations, repeat modes, database migrations, rescan merging.
- **Manual on devices:** headphones unplugged, incoming call, denied permission, deleted file, Bluetooth buttons, narrow window, keyboard only.
- **Data:** MP3, M4A, FLAC, WAV, OGG, a corrupt file, missing tags, non-English names, and a library of a few thousand tracks.

## Risks and limits

- **Windows media controls** depend on a young package. If it fails, try `smtc_windows`.
- **Writing tags on Android** needs the user’s permission for each protected file. If it proves unreliable, ship app-only edits and document that.
- **Folder access on Android** differs between versions. Start with MediaStore and a folder filter.
- **Battery managers** on some phones stop background audio; test and document.
- **Out of scope:** iPhone, Mac, streaming, downloads, Snaptube, cloud sync, online biographies, synced lyrics.

## Next steps

1. Confirm or change the open decisions.
2. Run Phase 0 before designing every screen in detail.
3. Hand this plan and the brief to the implementation AI one phase at a time.
