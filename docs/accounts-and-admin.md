# Accounts and admin

The server owns every rule here; the app shapes its screens around the answers.

## Sign-up modes

A server is `open`, `invite` or `closed` (`GET /api/auth/registration`). The register screen asks
first: invite-only adds a code field, closed disables the form. A first Google or Discord sign-in
also creates an account, so the code travels to `/login?invite=` and on to the OAuth URL. If the
mode can't be read (an older server), the app treats it as `open` and lets the server refuse.

## Playlists

Account → Playlists creates, renames, reorders and deletes them; the Playlist button on a title's
page adds or removes it (`features/social/playlist_sheet.dart`). Collections are a different thing:
admins curate them on the web and they arrive as home rows.

## Backup sources

While an admin has a source switched off, `GET /api/shows/:id` answers with the backup's payload
and a `fallback` field, which becomes `Show.servedFrom`. The two sets of ids are used for different
things:

| Uses the backup's ids | Stays on the saved entry |
|---|---|
| Seasons, episodes, playback, downloads, watch parties, recommendations | Watchlist, favourite, rating, playlists, share |

A link straight into the player (Continue Watching, History) still carries the old ids. It fails to
load, and only then does the watch screen ask for the backup and move across (`_openOnBackup`). An
episode is matched by its number; if none matches, the title's page opens instead.

### Shared watch progress

Progress is shared between a title and its backup. `core/progress_overlay.dart` ports the web's
`overlayProgress`: rows are matched by episode label and the most recently watched side wins.

Labels are written as `S1E2`, unpadded, because the web compares the strings. Rows saved by app
versions up to 1.9.0 read `S01E02`: the app still understands them, the web doesn't match them
across a backup pair until the episode is played again.

## TV sign-in and verification

Account → Profile → Sign in a TV approves the code a television is showing
(`POST /api/auth/device/claim`). The same tab resends the verification email while the address is
unverified.

## Admin screen

Besides hosting points and scheduled sync:

- **Sign-ups** — the mode, and invite codes (create, copy link, revoke).
- **Sources** — enable or disable each one, clear its cache, pick its backup, capture title
  names, and review or correct the matches.
- **Server updates** — check, install (with a confirmation), cancel, and the history.
- **App version** — the latest and oldest accepted builds, blocking, and APK upload. An upload is
  labelled with the latest version already saved, so set that first.
- **Health** — uptime, memory, requests, errors, cache hit rate, proxy retries.
- **Audit log** — who changed what, newest first.

The power controls are gone because the server no longer has them.
