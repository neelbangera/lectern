# Google

Google sign-in and the read-only Drive client. Setup and scope choice:
[docs/SETUP.md](../../../docs/SETUP.md).

| File | Holds |
| --- | --- |
| [GoogleOAuth.swift](GoogleOAuth.swift) | `GoogleError`, `GoogleOAuthClient` (URLs and token requests), PKCE, redirect parsing, token types |
| [GoogleAuthorizer.swift](GoogleAuthorizer.swift) | `GoogleAuthorizer` actor (sign-in, refresh, sign-out) and the protocols it takes: `GoogleTransport`, `GoogleTokenStore`, `GoogleWebSignIn` |
| [GoogleDriveClient.swift](GoogleDriveClient.swift) | `GoogleDriveClient`, which implements `DriveClient` and adds `folders()` and `metadata(fileID:)` |
| [GoogleSystemServices.swift](GoogleSystemServices.swift) | The real services: token file (`GoogleTokenFile`), runtime client ID config (`GoogleClientConfigFile`), `URLSession` transport, `ASWebAuthenticationSession` sign-in |

## Rules

- **Client ID:** Loaded from `Info.plist` (`GoogleClientID`) if bundled, or at
  runtime from `~/Library/Application Support/Lectern/config/google-oauth.json`
  (editable directly in Settings → Accounts). Clean release builds omit
  `GoogleClientID` from `Info.plist` so no personal OAuth config is ever
  distributed. With no client ID configured, sign-in reports `notConfigured`.
- **Errors:** `GoogleError` never carries a token, URL, or client ID, because
  job errors are stored and shown. Google's error codes pass through
  `shortGoogleCode` first.
- **Ending a sign-in:** only the owner's sign-out deletes the tokens. No failure
  does, including `invalid_grant`, which asks for a new sign-in. That sign-in
  replaces the saved tokens.
- **Refresh:** parallel callers share one refresh. A 401 from Drive gets one new
  token and one more try.
- **Threads:** `ASWebAuthenticationSession` calls its completion handler off the
  main thread. The closure must stay `@Sendable`; one that inherits main actor
  isolation crashes at runtime.

## Dev check

In a debug build, set `LECTERN_DEV_DRIVE_CHECK` to a folder link, folder id, or
part of a folder name. The app signs in if needed, writes the folder and its
subfolders to standard error, and quits. Run the binary directly, because `open`
with `--env` and `--stderr` failed to launch it (error -10810):

```sh
LECTERN_DEV_DRIVE_CHECK=301 build/Lectern.app/Contents/MacOS/Lectern 2>media/dev/drive-check.log
```

It also prints the saved sign-in's age and the refresh lifetime Google stated.

The 7-day re-sign-in check (T-20) is due on or after 2026-11-09. Record its
result in the T-20 row of the Status table in `docs/ORCHESTRATION.md`.
