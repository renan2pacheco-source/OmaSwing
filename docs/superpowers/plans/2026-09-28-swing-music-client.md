# Swing Music client: implementation plan

## Goal

Adapt OmaSpotify into a Quickshell client for a user-hosted Swing Music server while preserving the current Spotify version until the Swing path works.

## Phases

1. **Connection and authentication** — configurable server URL, username/password login against `POST /auth/login`, keep credentials out of persistent storage, handle errors safely, and verify the authenticated session.
2. **Library and search** — map Swing API responses into the existing track, album, artist, playlist, and favorite views; add paging and empty/error states.
3. **Playback and MPRIS** — establish whether Swing's stream endpoint supports seeking and range requests; implement playback and MPRIS only after validating the server behavior.
4. **Identity and packaging** — change plugin identity, labels, defaults, and documentation for Swing Music; retain a clear upgrade path for existing OmaSpotify users.
5. **Spotify cleanup** — remove OAuth, librespot, and Spotify-only features after the Swing replacement is complete and validated.

## First vertical slice

Add a small Swing API/auth client with a configurable base URL and in-memory access token. Login must never log or persist the password/token. Keep Spotify implementation intact while the first connection path is proven.

## Acceptance

- Invalid URL, transport failure, and rejected credentials produce safe actionable errors.
- Successful login stores only the access token in process memory.
- No server password or access token appears in logs, source defaults, or persistent storage.
- API base URL can be changed by the user.
