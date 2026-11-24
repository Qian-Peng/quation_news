# Verification — 2026-11-24

- Native Swift compilation and pure core executable tests pass: JSON decoding, UTC parsing, initial silent baseline, cross-channel ID dedup, filters, independent banners/sound, timed mute and pause, resumable catch-up.
- Real public REST request succeeded. Live installed UI showed Chinese stories, Beijing times, WebSocket connected state and subsequent sync updates.
- UI tested adding Binance alongside main: combined feed displayed both channels. Restored main-only default after testing.
- System notification permission enabled and confirmed as 已允许 in app. Sent test notifications. A visible banner was not captured during computer-use screen sharing; system settings suppress banners while sharing. No global sharing/focus settings were changed.
- Native card screenshot inspected. Window resizable, close action implemented to hide while monitor continues.
- Independent code review found stale removed-channel errors and non-resumable pagination. Fixed both; reviewer confirmed no important regression. Catch-up yields after three pages and resumes later.
- App installed in ~/Applications and desktop symlink created. Preferences stay local. No autostart enabled.
- Generated transparent PNG icon with built-in image_gen, converted to all standard ICNS sizes. Prompt saved under Assets.

Limits: no automated full network fault-injection suite; sleep cannot receive realtime; app restart silently establishes a fresh baseline. Local ad-hoc code signing, not a public notarized release.
