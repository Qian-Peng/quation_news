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

## Scrolling performance fix
- Reproduced expensive main-thread merging: 300 rows × 10 merges took 7.169 s in an optimized build. Cached timestamp parsing/display reduced the same workload to 0.008 s.
- Removed unchanged connection/error/item publications; cached filtered list; isolated the scroll subtree with Equatable content and stable single-root rows.
- Added Performance.swift with a generous 0.5 s regression ceiling and tests for timestamp changes, API encoding round-trip, invalid time and sort tie-breaks.
- Built and installed; exercised scrolling down multiple pages and back to top in the live seven-channel feed. This checks interaction, not an instrumented frame-rate measurement.
- Independent read-only review found no important regressions.

## BlockBeats integration — 2026-11-27
- Authorized environment key verified against the official API without displaying or writing the secret. Live adapter fetched 50 all-news items and 50 important items successfully.
- Imported the environment key into macOS Keychain using the installed app; no key is embedded in source, preferences, or build output. GUI restart loaded news using Keychain.
- User explicitly requested no cross-subscription deduplication: all/important entries retain distinct IDs and independent alerts. Same-subscription polling suppresses repeat alerts only. Distinct providers cannot collide.
- Tests cover timestamp conversion, body sanitization, application-level errors, source IDs, separate subscriptions, importance, ASCII ticker boundaries next to Chinese, and stable ordering on equal timestamps/numbers.
- Independent review found Chinese-adjacent ticker matching and equal-time row-order issues; both reproduced by failing tests and fixed.
- Default BlockBeats poll interval is 300 seconds per subscription, configurable, with separate worker/backoff. Existing Equation subscriptions and preferences retained.
- On a later local ad-hoc signed rebuild, Keychain returned user-cancelled authorization (-128). Added nonblocking load and a retry button; Equation polling continues while BlockBeats awaits system authorization. Automated control of SecurityAgent is disallowed. Final UI verification subsequently confirmed authorization completed: both all-news and important copies of the same BlockBeats headlines displayed as separate rows, with no credential error.

## BlockBeats merged tags — 2026-11-27
Latest user request supersedes the earlier separate-row policy. BlockBeats identity is again provider + story number; all/important channels are unioned and importance is retained on refresh. UI displays a blue BlockBeats news tag and an orange important tag on the same row. Tests cover both arrival orders, one alert, provider isolation and retained tags. Build, core/adapter tests and performance regression checks pass.
