# Swing Music completion implementation plan

> Execute inline with test-driven development. Preserve existing uncommitted work; commit only changes whose ownership and scope are clear.

**Goal:** Complete the OmaSpotify interface using the HP's Swing Music library, without routing Swing actions to Spotify.

**Architecture:** Keep the existing QML pages and service contract. Route Swing operations through `SwingApi.qml` and playback through `SwingPlayer.qml`; keep provider-specific state isolated and retain Spotify until Swing is proven. Use the installed server's actual endpoint contracts rather than assuming feature parity.

**Stack:** Quickshell/QML, Qt, Python 3, mpv, Swing Music HTTP API.

**Specification:** Approved scope in conversation; baseline plan `docs/superpowers/plans/2026-09-28-swing-music-client.md`.

## Global constraints

- Never log or persist passwords or tokens; do not put them in URLs or process arguments.
- Swing actions must not invoke Spotify endpoints; preserve existing Spotify data and uncommitted work.
- Keep the OmaSpotify layout and verify visible changes in the real shell; describe anything not verified.
- Verify server capabilities and authentication before exposing an action. Avoid fake recommendations or inactive controls.

## Ordered dependencies and acceptance

1. **Session isolation and playback correctness** — `SwingAuth.qml`, `SwingApi.qml`, `SwingPlayer.qml`, `Service.qml`, `scripts/swing-player.py`, integration tests. Test session changes, network failures, queue end, process cleanup, controls and stale responses. Then verify login → search → play/pause/seek/next against the HP with credentials entered only through the UI. This precedes all page integrations.
2. **Favorites mutations** — inspect `/favorites/add`, `/favorites/remove` and current favorite state; implement authenticated operations, busy/error states and session-safe callbacks. Test add/remove/duplicate clicks and failed/stale responses; wire search, library and current track without Spotify calls. Depends on 1 and the existing paginated favorite listing.
3. **Search, artwork and item details** — inspect Swing search/image/album/artist contracts; implement pagination, artist and album mapping, authenticated artwork and navigation. Test multiple pages, empty results, encoded names, missing artwork and changed sessions. Depends on 1.
4. **Playlists and sidebar** — inspect `/playlist` endpoints and permissions; list/open/create/edit playlists, including paging and artwork, keeping provider-specific state separate. Test ownership, duplicate tracks, write failures and account switches. Depends on 1–3.
5. **For you and Discover** — inspect `/nothome` and available recommendation/history endpoints. Populate existing pages with accurately labeled Swing data and real empty states; do not imply Spotify recommendations. Test empty and partial datasets, no history and no Spotify requests. Depends on 3–4.
6. **Listening and scrobbling** — inspect Swing scrobble/history contracts and ownership; submit and display listening history without counting seek/restarts twice. Test short plays, transitions, offline errors and session changes. Depends on 1 and 5.
7. **Playback completeness and desktop integration** — implement shuffle, repeat, queue editing and MPRIS, using a single source of playback state. Test automatic advance, end of queue, duplicate tracks, MPRIS controls, logout and process termination. Depends on 1 and 4.
8. **Settings, identity and visual QA** — adapt account/server controls, shortcuts, mini-player and messages; remove or disable genuinely unsupported Spotify-only operations in Swing mode. Compare live screenshots at the reference size and a smaller window; check focus, scroll, accessibility, clipping and every navigation/control. Depends on 1–7.
9. **Release gate** — run `PATH="/usr/lib/qt6/bin:$PATH" WAYLAND_DISPLAY=wayland-1 scripts/test.sh`, `git diff --check`, live HP end-to-end checks and a security review of token handling. Review and commit only scoped, verified changes; do not remove Spotify until its replacement is validated and removal is explicitly authorized.

## Execution notes

- Session change now invalidates the old token and pending favorites response; regression verified.
- Favorites add/remove, duplicate-click protection and stale-list protection implemented; live HP and visual verification remain.
- Track search pagination and provider-switch clearing implemented; artist/album search and artwork remain.
- Shuffle and repeat controls implemented; exhaustive queue ordering, automatic-advance and desktop/MPRIS tests remain.
- Swing playlist list, tracks, creation and adding tracks are wired; removal, reordering, artwork and live-server validation remain. Long playlists must be fully loaded before starting the entire playlist.

## First task: session-change cancellation

**Files:** `SwingAuth.qml`, `SwingApi.qml`, `Service.qml`, `tests/tst_swing_auth.qml`, `tests/integration/SwingPlayer.qml`.

- [x] Write a regression test for a favorites request started under one server/session and completed after changing either; the old response must not alter the current library or leave a new request blocked.
- [x] Run the Quickshell integration regression; confirm it fails because the server change retains credentials and the loading state.
- [x] Invalidate the old login on server change, which resets session-bound favorites state and ignores stale replies. The new server requires its own login.
- [x] Run the targeted tests, the integration test `WAYLAND_DISPLAY=wayland-1 python3 tests/test_swing_player.py`, and `git diff --check`.

## Review focus

- Expired/replaced sessions must not expose stale data or stop new requests.
- HTTP failures and unexpected content must not silently present incomplete collections as complete.
- Playback logout must terminate mpv and avoid credentials in arguments, logs and persistent files.
- Identical track hashes on different servers/accounts must never share mutable library or queue state.
- Spotify-only actions must never run while Swing is active, including background timers and keyboard shortcuts.
