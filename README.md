# CodaPulse

Native macOS Navidrome desktop music player and interactive WidgetKit companion styled in **Tokyo Night Storm** (`#1a1b26` / `#24283b` / `#292e42`, soft `#bb9af7` to `#7dcfff` edge glow, radial micro-dash backdrop, JetBrains Mono fallback).

## Features

- **Navidrome / Subsonic API v1.16.1**: Salted MD5 token auth (`CryptoKit`), Albums, Artists, Playlists, Search (`search3`), Liked (`getStarred2` / `star` / `unstar`), and scrobbling.
- **Native macOS Playback**: `AVQueuePlayer` streaming, local cover art disk caching in the shared App Group container, audio format/sample-rate/bitrate readout, interactive waveform seek bar, shuffle/repeat/volume, and Up Next queue strip.
- **System Integration**: `MPNowPlayingInfoCenter` metadata + artwork and `MPRemoteCommandCenter` keyboard media key support.
- **Interactive WidgetKit Extension**: `systemMedium` and `systemSmall` Now Playing widgets with `AppIntent`-powered play/pause, previous, and next controls synced via App Group + Darwin notifications.
- **Public-Repo Safe**: Zero hardcoded server URLs, usernames, passwords, IPs, or hostnames. Server URL and username live in the Team-ID-prefixed App Group `UserDefaults` (`$(TeamIdentifierPrefix)au.kedge.codapulse`, resolved from `Info.plist` at runtime), and the password lives in macOS Keychain.

## Build

```bash
xcodegen generate
xcodebuild -project CodaPulse.xcodeproj -scheme CodaPulse -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

To run with signed App Group & WidgetKit registration, open `CodaPulse.xcodeproj` in Xcode, select your Apple Development Signing Team on both `CodaPulse` and `CodaPulseWidget`, and press Run (`Cmd+R`).
