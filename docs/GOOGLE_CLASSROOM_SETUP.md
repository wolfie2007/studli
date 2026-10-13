# Google Classroom setup for Studli

Studli does not use Firebase, a backend, or committed OAuth credentials. The Android build receives the Google **Web OAuth client ID** through the compile-time `STUDLI_GOOGLE_SERVER_CLIENT_ID` dart-define. The single source of truth for scopes and configuration is `lib/features/classroom_sync/classroom_config.dart`.

## Google Cloud Console

1. Open [Google Cloud Console](https://console.cloud.google.com/) and create or select the project that will own Studli's OAuth consent screen.
2. Open **APIs & Services → Library**. Enable **Google Classroom API** and **Google Drive API**.
3. Open **Google Auth Platform → Branding** (called **OAuth consent screen** in some Console layouts). Choose **External** unless your university Workspace administrator requires **Internal**.
4. Enter the app name `Studli`, support email, and developer contact email. Do not add analytics or unrelated services.
5. In **Audience**, keep publishing status at **Testing**. Add your university Google account under **Test users**. Testing-mode authorizations expire after seven days unless the app only requests basic profile scopes, so reconnect prompts during development are expected.
6. In **Data Access**, add exactly these scopes:
   - `https://www.googleapis.com/auth/classroom.courses.readonly`
   - `https://www.googleapis.com/auth/classroom.courseworkmaterials.readonly`
   - `https://www.googleapis.com/auth/classroom.coursework.me.readonly`
   - `https://www.googleapis.com/auth/classroom.announcements.readonly`
   - `https://www.googleapis.com/auth/drive.readonly`
7. Complete the consent-screen declarations. `drive.readonly` is currently classified by Google as a **restricted** scope. A public launch therefore requires restricted-scope verification unless an exception applies. Because Studli has no server and does not transmit Google data off-device, the separate annual third-party security assessment condition for server-side storage/transmission does not apply as written, but Google makes the final verification determination. Testing mode with listed test users does not require publishing the app.

## OAuth clients

The Android package name is `app.studylibrary.study_library`.

1. Get the debug SHA-1 in PowerShell:

   ```powershell
   & "D:\SDK\java\jdk-17.0.20.1+1\bin\keytool.exe" -list -v -alias androiddebugkey -keystore "$env:USERPROFILE\.android\debug.keystore" -storepass android -keypass android
   ```

2. Get the release SHA-1 from the real upload/release keystore (replace the path and alias):

   ```powershell
   & "D:\SDK\java\jdk-17.0.20.1+1\bin\keytool.exe" -list -v -keystore "D:\secure\studli-upload.jks" -alias "studli"
   ```

3. Open **Google Auth Platform → Clients → Create client → Android**. Use package `app.studylibrary.study_library` and the debug SHA-1. Create a second Android client with the same package and the release SHA-1. If Play App Signing is enabled, also add an Android client for the Play Console app-signing SHA-1.
4. Create one **Web application** OAuth client. No redirect URI is needed because Studli has no backend. Copy its client ID (the value ending in `.apps.googleusercontent.com`). The current Android Credential Manager implementation uses this as `serverClientId` while Android clients validate package/signature identity.
5. Do not commit the client ID into Dart, Gradle, or a JSON file. Build with:

   ```powershell
   flutter run --dart-define=STUDLI_GOOGLE_SERVER_CLIENT_ID="YOUR_WEB_CLIENT_ID.apps.googleusercontent.com"
   flutter build apk --release --dart-define=STUDLI_GOOGLE_SERVER_CLIENT_ID="YOUR_WEB_CLIENT_ID.apps.googleusercontent.com"
   ```

## Real-device QA checklist

- Install a build signed with a SHA-1 registered in the Cloud project.
- Confirm a user who never connects sees no Classroom subjects, badges, files, or background work.
- Connect the test university account and review that Google's consent screen lists only the five scopes above.
- Verify only active courses in which the account is a student appear; archived and teacher-only courses must not appear.
- Enable a short- and a very-long-named course. Create a new subject for one and map the other to an existing subject; verify no overflow at large font size.
- Preview first sync. Confirm file count, known total size, unknown-size wording, and explicit confirmation before any download.
- Verify PDFs, PNG/JPEG/WebP images, Google Docs, and Google Slides. Docs/Slides must arrive as PDFs. Verify videos, links, DOCX, PPTX, ZIP, and other unsupported entries are named in **Sync details** and are not imported.
- Interrupt a sync by leaving the app, disabling connectivity, and disconnecting Google. Reopen and confirm there is no corrupt/partial library item and completed downloads remain usable offline.
- Delete a synced file, wait past Undo, then sync twice. It must not return. Use **Reset memory**, sync again, and confirm content-hash dedupe prevents another local copy when the original content still exists elsewhere.
- Edit or delete the source file as a teacher/test owner. A source deletion must leave Studli's local copy. A source edit must not replace the v1 local copy.
- Force low storage and confirm sync stops before downloading. Cause one Drive permission failure and confirm the rest of the batch completes with **Some files need attention**.
- Run **Sync now** from Settings and from the mapped subject. Verify new badges appear only for newly imported files and clear after opening the subject.
- Put the device on metered mobile data and wait/force the WorkManager job: background sync must wait. On unmetered Wi-Fi with battery/storage constraints satisfied, it may run. If silent Google authorization is unavailable, Settings must show **Reconnect needed** without retry looping.
- Disconnect. Confirm Google authorization is revoked, course links/sync memory are removed, scheduled work is canceled, and every downloaded Studli file remains readable, searchable, favoritable, and included in a local backup.
- Exercise the Library/Search/Favorites/Settings nav pill, horizontal tab swipes, back navigation, and large-text layout after sync; confirm navigation state and the porcelain navigation surface are unchanged.
