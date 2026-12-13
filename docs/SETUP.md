# Google Drive setup (optional — advanced)

Lectern ships with a built-in public Google iOS OAuth client ID, so most users
can just click **Sign In** next to Google Drive in onboarding or **Settings →
Accounts** without doing any setup here. Each person signs in to their own
Google account and tokens stay strictly on their own Mac.

Follow these steps only if you want to create and use **your own** Google Cloud
OAuth client ID instead of Lectern's built-in one. Allow about 10–15 minutes.

## What we use and why

- **Consent screen: External, Testing, with your Google account as a test user.**
  Personal Google accounts cannot use Internal (which requires a Google
  Workspace organization). Testing requires no Google app verification.
- **Client type: iOS.** Google's iOS OAuth client type has no client secret,
  supports PKCE, and redirects to a custom URL scheme handled by macOS's
  `ASWebAuthenticationSession`.
- **Scope: `https://www.googleapis.com/auth/drive.readonly`.** Narrowest scope
  that can list and download files inside folders instructors shared with you.
  It is strictly read-only: Lectern cannot create, edit, rename, share, or
  delete files in Drive.

## Steps

1. **Check access to your slide folder.** Sign in to your Google account in your
   browser and confirm you can open your course's slide folder in Google Drive.

2. **Create a Google Cloud project.** Go to `https://console.cloud.google.com`,
   open the project picker at the top, click **New project**, name it `Lectern`,
   and select it.

3. **Enable the Google Drive API.** Search for `Google Drive API`, open it, and
   click **Enable**.

4. **Configure the OAuth consent screen.** Open **Google Auth Platform** (or
   **APIs & Services → OAuth consent screen**):
   - App name: `Lectern`
   - User support email & developer contact email: your Google address
   - Audience / User type: **External**

5. **Add yourself as a test user.** Under **Audience → Test users**, add your
   Google email address. Keep Publishing status on **Testing** (see below for
   the 7-day token lifetime note).

6. **Add the read-only Drive scope.** Under **Data Access** (or **Scopes**),
   click **Add or remove scopes**, add
   `https://www.googleapis.com/auth/drive.readonly`, and save.

7. **Create an OAuth client.** Go to **Clients** (or **Credentials → Create
   credentials → OAuth client ID**):
   - Application type: **iOS**
   - Name: `Lectern macOS`
   - Bundle ID: `com.neelbangera.lectern` (or your custom `LECTERN_BUNDLE_ID` if
     you changed it when building)
   - Leave App Store ID and Team ID blank

   Click **Create** and copy the **Client ID** (it ends in
   `.apps.googleusercontent.com`).

8. **Give the Client ID to Lectern (no rebuild needed).** Pick either option:

   - **In the app (easiest):** Open **Lectern → Settings → Accounts**, paste
     your Client ID into **Google Client ID**, click **Save**, then click
     **Sign In** next to Google Drive.
   - **Via config file:** Create
     `~/Library/Application Support/Lectern/config/google-oauth.json` (mode
     `0600`) with:

     ```json
     {
       "clientId": "YOUR-CLIENT-ID.apps.googleusercontent.com"
     }
     ```

   This file lives in `~/Library/Application Support/Lectern/config/`,
   completely outside any git repository. Never commit your client ID to git.

9. **First sign-in.** Click **Sign In** next to Google Drive in Settings. Google
   will show an "app isn't verified" warning because your personal project is in
   Testing — continue through it and confirm the prompt only asks for read-only
   Google Drive access.

## Refresh token lifetime (7 days in Testing)

Google expires refresh tokens after **7 days** for OAuth apps in **Testing**
mode. When that happens, Lectern displays a "Drive re-sign-in needed" banner and
you can sign in again in Settings.

To avoid re-signing in weekly, you can click **Publish app** on your Google Auth
Platform **Audience** page (do not submit for verification; keep it unverified
for personal use), then sign out and sign in once in Lectern so the new refresh
token has no 7-day limit.

## Troubleshooting

- **"Access blocked" / "not a test user":** Add your Google email under **Test
  users** (step 5).
- **Invalid client or redirect error:** Verify the client type is **iOS** and
  the Bundle ID matches `CFBundleIdentifier` (`com.neelbangera.lectern`).
- **Signed in, but slide folder list is empty:** Confirm the signed-in Google
  account has access to the shared folder in Google Drive (step 1).
