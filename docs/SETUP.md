# Google Drive setup (owner steps)

Lectern reads the course slide folders in your Google Drive. These steps create
the Google Cloud project and the client ID that Lectern's sign-in uses. Do them
once, in **Brave** (not Chrome). Allow about 15 minutes.

Google changes this console often, and the menu names below were not checked
against the live console. If a name doesn't match, look for the description
in the step.

## What we chose and why

- **Consent screen: External, Testing, you as the only test user.** A personal
  Google account can't use Internal, which is for Workspace organizations.
  Testing needs no Google review and is enough for one user.
- **Client type: iOS.** Use Google's iOS type for the macOS app. It has no
  client secret, supports PKCE, and its redirect is a custom URL scheme, which
  is the first option in T-20. Google's Desktop type uses loopback redirects
  instead.
- **Scope: `https://www.googleapis.com/auth/drive.readonly`.** It is the
  narrowest scope that can list a folder someone else shared with you and
  download or export its files. `drive.file` only sees files the app created or
  you open with Google's file picker, so it can't list the instructor's folder.
  `drive.metadata.readonly` can list but can't download or export.

**What this scope can't do:** create, edit, rename, move, share, or delete
files, and it can't change permissions. It can read everything in your Drive,
not only the slide folder. Lectern's code limits it to the folder; Google
doesn't.

## Steps

1. **Check the account.** In Brave, sign in to the Google account you'll use
   for Lectern, then open the course's slide folder in Drive. If the folder
   doesn't open, stop. Lectern can only read a folder that account can see.

2. **Create the project.** Go to `console.cloud.google.com`. Open the project
   picker at the top, choose **New project**, name it `Lectern`, and click
   **Create**. Select it in the picker.

3. **Enable the Drive API.** Type `Google Drive API` in the search bar at the
   top, open the result, and click **Enable**. Wait until it shows as enabled.

4. **Set up the consent screen.** Search for `Google Auth Platform`. Older
   consoles call this page "OAuth consent screen". Fill in:
   - App name: `Lectern`
   - User support email and developer contact email: your Google address
   - Audience (or User type): **External**. If only Internal is offered, stop
     and report it.

5. **Add yourself as a test user.** On the same pages, find **Test users** and
   add your Google address. Find **Publishing status** and check that it says
   **Testing**. Publishing is optional and comes later; see
   [Sign-in every 7 days](#sign-in-every-7-days-t-20-still-verifies-this).

6. **Add the scope.** On the Data Access page (the wizard may call it Scopes),
   click **Add or remove scopes**. Find `https://www.googleapis.com/auth/drive.readonly`
   by its text, tick it, and save. Google may warn that it is a restricted
   scope. That is expected in Testing. Don't add other Drive scopes.

7. **Create the client.** Go to **Clients**. Older consoles use Credentials →
   Create credentials → OAuth client ID. Click **Create client**, then:
   - Application type: **iOS**
   - Name: `Lectern macOS`
   - Bundle ID: `com.neelbangera.lectern`. This is `CFBundleIdentifier` in
     `tools/build-app.sh`; use the value there if it has changed.
   - Leave App Store ID and Team ID blank.

   Click **Create**.

8. **Copy the client ID.** It ends in `.apps.googleusercontent.com`. This
   client type has no client secret, so don't create one.

9. **Save the client ID in the ignored config file.** In Terminal:

   ```sh
   mkdir -p ~/Documents/lectern/media/dev
   ```

   In a plain text editor, create `~/Documents/lectern/media/dev/google-oauth.json`
   with this content, replacing the placeholder with your client ID:

   ```json
   {
     "clientId": "YOUR-CLIENT-ID.apps.googleusercontent.com"
   }
   ```

   Then confirm Git ignores it:

   ```sh
   cd ~/Documents/lectern && git check-ignore -v media/dev/google-oauth.json
   ```

   It should print `.gitignore:2:media/`. If nothing prints, stop and don't
   commit anything.

   Keep the client ID out of chats, commits, and docs. It isn't a secret, but
   it identifies your project.

10. **First sign-in (after T-20 ships).** Lectern opens Google sign-in. Use the
    account from step 1. If Google asks you to sign in through a browser, finish
    it in Brave. Google may say the app isn't verified. That is expected in
    Testing, so continue. The consent screen should describe read-only Drive
    access. If it asks to edit, delete, or manage files, cancel and report it.

## Sign-in every 7 days (T-20 still verifies this)

An app in Testing gets refresh tokens that expire after 7 days, according to
Google's documented behavior for Testing apps. T-20 has to confirm this for this
client and scope and record the real interval.

- **What changes:** expect a Google sign-in about once a week. Lectern should
  show a "Drive re-sign-in needed" banner when that happens.
- **What to do:** click sign in and finish it in Brave.
- **To stop the weekly sign-in:** the limit is on Testing apps, so publish the
  app. On the Audience page, click **Publish app**. This doesn't need Google's
  review, because an app only you use can stay unverified. You'll keep seeing
  the "unverified" warning at sign-in, and don't apply for verification. Sign in
  again afterwards, because the old token keeps its 7-day limit. To undo this,
  use **Back to testing** on the same page.

After publishing, a sign-in can still end if the token goes unused for six
months, you revoke Lectern's access, or Google changes its rules.

## If something breaks

- **"Access blocked" or "not a test user":** add your address under Test users
  (step 5).
- **Sign-in fails with an error about the client or redirect:** check the bundle
  ID (step 7) and that the config file has the right client ID (step 9).
- **Sign-in works but the folder is empty:** the signed-in account can't see the
  folder (step 1).

## For the app build (T-20)

The redirect URL scheme is `com.googleusercontent.apps.` followed by the client
ID with `.apps.googleusercontent.com` removed. `tools/build-app.sh` reads the
client ID from the absolute path `~/Documents/lectern/media/dev/google-oauth.json`,
not from a repo-relative path, because `media/` is absent from worktrees, and
writes it into the built app's Info.plist.
