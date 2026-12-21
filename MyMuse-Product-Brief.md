# MyMuse — Product Brief

## Purpose
MyMuse is a personal music player for **Android phones and Windows laptops**. First release plays audio files the user already has on their device. It does not search or stream a commercial music catalog. Keep playback usable, clear, and personal.

## Product and design direction
Use familiar music-app patterns: a library, playlists, a persistent mini-player, and a full Now Playing view. Spotify can be a usability reference for its library navigation, queue access, and playback controls, but create an original MyMuse visual identity and layout. On phones prioritize touch and gestures; on Windows prioritize mouse, keyboard, resizable layouts, and visible song details. Avoid copying Spotify branding or screen designs. Spotify’s support material describes its Now Playing and queue controls, and its desktop redesign uses a library sidebar with search and filtering ([Now Playing](https://support.spotify.com/om-en/article/now-playing/), [queue](https://support.spotify.com/uk/article/play-queue/), [desktop redesign](https://newsroom.spotify.com/2023-06-20/spotify-desktop-experience-redesign-your-library-and-now-playing-views-customize/)).

## Main features

1. **Local music library:** Find and play audio files available to the user on that device. Let the user choose folders or files where platform permissions require it. Show title, artist, album, duration, and artwork when available. Include search and useful sorting.
2. **Playback:** Play/pause, previous/next, seek by dragging the progress bar, show elapsed and remaining time, and keep audio playing in the background. Provide system/lock-screen controls where supported. Include repeat off, repeat all, and repeat one.
3. **Queue:** Show upcoming tracks and allow reordering/removing them. On Android, swiping a song left adds it to the queue; provide an accessible menu/button alternative. On Windows use a context menu and keyboard-accessible actions.
4. **Playlists:** Create, rename, and delete playlists; add/remove tracks; reorder tracks manually; sort by title A–Z/Z–A and date added newest/oldest; optionally set a playlist image. Make clear whether sorting changes the saved order or only the current view.
5. **Liked Songs:** Include a built-in playlist. A like/unlike action adds or removes a track from it.
6. **Song details:** Let users edit title, artist, album, and artwork. Clarify that editing may update the audio file’s tags where supported; otherwise save app-specific metadata. Don’t alter files without user action.
7. **Lyrics:** Show lyrics when present. Let users add or edit plain-text lyrics for a track, saved with the library metadata. Synchronized lyrics are optional later work.
8. **About this music:** Show artist information and album description only when metadata is available or user-provided. Don’t imply an online biography service exists in the first version.
9. **Sound Capsule:** A listening-stats view with daily minutes and monthly summary, top five tracks with play counts, and top five artists. Define a play consistently (suggestion: count after 30 seconds, or when a shorter track finishes) and store stats privately on-device. Explain that stats begin accumulating after MyMuse is installed and cannot know earlier listening.

## Navigation suggestion
Phone: bottom navigation for **Home/Library**, **Search**, and **Playlists**; persistent mini-player above it; tap the mini-player for Now Playing. Put Sound Capsule in Library or profile/menu. Windows: library/playlist sidebar, main content area, and persistent bottom playback bar; open queue and lyrics in an accessible side panel.

## First-release boundaries
- Android and Windows only; no iPhone or Mac.
- Local playback only; no Snaptube integration, online catalog, cloud storage, or downloading from third-party services.
- No account required. Keep the first version usable offline.
- Support common audio formats using platform playback capabilities; show a clear message for unsupported or inaccessible files.
- Keep advanced sync, online artist/album descriptions, synced lyrics, and cloud backup as later possibilities.

## Important behavior and accessibility
- Ask for media/folder access only when needed and explain why. Respect Android scoped storage and user-selected folder access.
- Gestures must have visible alternatives; support keyboard navigation and screen readers.
- Preserve playlist and metadata changes across restarts. Handle missing files gracefully.
- Keep the player responsive while scanning a large library; show scan progress and allow rescanning.

## Handoff request
Next AI: turn this brief into a concise design specification with screen list, navigation, key states, and interaction flows. Keep the scope and platform boundaries above. Then implementation AI: build the approved design for Android and Windows, document setup, and report limitations. Do not add online music downloading or unsupported Snaptube control.
