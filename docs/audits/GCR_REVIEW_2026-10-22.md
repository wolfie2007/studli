# Google Classroom review — 22 October 2026

Historical pre-rebuild review. The owner subsequently approved implementation; see [rebuild delivery and verification](GCR_REBUILD_DELIVERY_2026-10-22.md) for the current status. Findings and measurements below describe the reviewed baseline.

## Verdict in plain English

The main problem is that Studli presents a complicated file importer as “sync,” without giving the student a clear picture of what has arrived, what is missing, what changed, or what to do next. Some of the confusing wording also hides real implementation faults. A visual cleanup alone would leave those faults in place.

I recommend replacing the GCR setup and management screens, correcting the download/account problems, and keeping the useful safeguards already in the storage and download code. This is a review and proposal, not an implementation of that redesign. Product approval is still required.

The most urgent findings are:

1. The normal Android background worker uses a sign-in path that requires an open app screen. It can falsely mark a working account as needing reconnection.
2. A valid Google Docs or Slides PDF export can be rejected because Studli compares its PDF size with the size of the original Google document.
3. The storage estimate misses temporary extra copies and some subject copies.
4. A stalled download can prevent disconnect from finishing.
5. First download skips the review of files and sizes; recovery and update actions are missing or misleading.

Read [the proposed replacement experience](GCR_REDESIGN_PROPOSAL_2026-10-22.md) for the concrete flow to approve.

## What was reviewed and what was actually tested

This review uses the current working files on branch `main`, including the substantial uncommitted earlier remediation. Historical audit findings were checked against those files; an old finding was not assumed to remain broken. Existing user changes were preserved. The pre-existing `Fresh REF` deletions shown by Git were not caused or changed by this review.

Read all ten files in `lib/features/classroom_sync/`: configuration, models, controller, screens, Google clients, Drive failures, scheduler, diff/retry engine, repository and service. Followed their callers and shared behavior through onboarding, Settings, subject lists, material badges, reader details/bookmarks, subject/material creation/move/copy/deletion/Undo, schema migrations, settings, storage coordination, backup export/merge/replace, app resume, native manifest/build setup, and the existing Classroom tests. Inspected the installed Android Google sign-in and WorkManager implementations, rather than assuming “silent sign-in” works in a background engine.

Evidence labels below:

- **Code:** direct current-source trace; the stated condition follows from that path.
- **Probe:** reproduced with disposable host storage and fake network/session inputs through real Studli code.
- **Installed code:** traced through the exact locally installed package, including native Android code. This is strong implementation evidence, not a claim of a live-account/device reproduction.
- **Product gap:** missing capability or unclear policy, distinguished from an accidental implementation bug.

Observed verification:

| Check | Result |
|---|---|
| `flutter analyze` before probes | No issues |
| `flutter analyze` with the final diagnostic source | No issues |
| `flutter test` | All 198 existing tests passed |
| `flutter test tool/audits/gcr_review_probe_test.dart --reporter expanded` | All 12 observational probes passed, reproducing the documented current behavior |
| Narrow screen and large text | Actual Flutter layout reported a 117-pixel right overflow in the status action row at 320 × 740 logical pixels and 2× text |
| Independent backend review | Completed; findings checked against the current code, including background sign-in, export-size validation and revocation |

The probes are explicitly **observational diagnostics**, not tests declaring these defects desirable. They are outside the default `test/` suite. The overflow probe intentionally captures the rendering exception to document the defect; its passing result does not certify a good layout.

Baseline capture was skipped at the owner's request. No screenshots, APK install, emulator fixture reset, live Google login, account revocation, or real-account network request was performed. No app implementation, schema, dependencies, or Android configuration was changed. This review therefore does not certify emulator pixels, motion quality, live consent, or actual unattended background execution. The existing visual suite ran as part of `flutter test`; that is not GCR emulator visual QA.

## The actual end-to-end system

There is no Studli-hosted GCR backend or Firebase service in this implementation. The phone talks directly to Google's APIs. The local “backend” is the session adapter, importer, SQLite database and Android worker.

```text
Onboarding / Settings
    → connect sheet → ClassroomSyncController.connect
    → native Google authentication + authorization for six scopes
    → Classroom course pages + teacher-name requests
    → classroom_courses in local SQLite

Course enable / subject selection
    → find or create local subject → save mapping → schedule background work

Manual course download / Sync all / subject download button
    → obtain native authorization → enumerate course posts
    → retain only Drive-file attachments
    → hydrate each file through Drive → compare with local remote-item memory
    → record unsupported/unavailable/changed entries
    → download binaries or export Docs/Slides as PDF
    → check bytes/hash → shared local importer → local subject/material
    → remote_items status, local pointer, deletion exclusion and new flag

Background worker
    → separate Flutter engine/store/session → account check → course refresh
    → confirmed, enabled, ACTIVE courses → same sync service

Local deletion → durable “do not download again” exclusion
Disconnect → revoke attempt + clear connection/memory; keep materials
Merge restore → retain local GCR state; replace restore → reset connection
```

`classroom_courses` stores course identity, teacher/section/state, subject mapping, enabled/first-confirmation flags and last result. `remote_items` is keyed by `(remoteFileId, courseId)` and stores one post/source, remote metadata, local material ID, status, error, deletion exclusion and new flag. A separate lease table prevents two jobs for the same course. Account epochs fence old work after disconnect/account replacement. Google tokens are held in the session/client, not exported in portable backups.

## Findings: account and connection

### G01 — High: background sign-in requires the screen the worker does not have

**Installed code; independently confirmed.** `classroom_scheduler.dart:58` calls `silentClient`; `google_classroom_clients.dart:111` invokes `attemptLightweightAuthentication`. Installed `google_sign_in_android-7.2.17/lib/google_sign_in_android.dart:47` routes this through `_authenticate` and native `getCredential`. `GoogleSignInPlugin.java:227–235` explicitly requires an Activity and returns `NO_ACTIVITY` without one. Installed WorkManager `BackgroundWorker.kt:132` creates an engine with `applicationContext` and attaches no Activity. The sign-in layer maps this to `uiUnavailable`, suppresses it by default, and returns null (`google_sign_in-7.2.0/lib/google_sign_in.dart:414–500`). The scheduler then sets `classroomNeedsReconnect=true` and reports success.

**Student impact:** automatic downloads cannot use this normal Android path, and a valid connection can be labelled broken. Signing in again in the app does not correct the underlying background requirement. **Fix direction:** an account-bound, noninteractive native authorization path for the worker; only a real consent/revocation problem should request user reconnection. Prove it with the app process restarted and its screen closed. Existing fake-session tests bypass this exact boundary.

### G02 — Medium: disconnect after restart may not attempt Google permission revocation

**Installed code; independently confirmed.** The Android plugin's `_cachedAccounts` is in memory (`google_sign_in_android.dart:25`). Its `disconnect:112–130` revokes only accounts in that map, then clears credential state. App `google_classroom_clients.dart:122–126` initializes and calls disconnect without recovering the saved account. Controller `load:77` only reads local state.

**Trigger:** restart, open GCR, disconnect before any sign-in/refresh/download operation. **Impact:** local connection records are removed, but no native `revokeAccess` call is made for an empty cache. This is a proven unattempted revocation path, not an observed account-console result. Separate “disconnect from Studli” from verified removal of Google's grant; revoke the bound account explicitly and show recovery if Google is unreachable.

### G03 — Medium: account identity and account switching are too opaque

**Code/product gap.** The session exposes only account ID and the screen never displays the connected email/name (`google_classroom_clients.dart:24–38`; `classroom_sync_page.dart:198–301`). Switching accounts requires disconnect/reconnect; there is no clear switch action. `_bindAccount:139–163` can clear course mappings/memory on a changed or legacy owner during interactive connection.

**Impact:** students with personal and university accounts cannot easily establish which one is connected or understand why courses/mappings changed. Show the account, an explicit switch flow, and a clear explanation that downloaded files remain while course mappings are account-specific.

### G04 — Medium: some connection failures have no visible explanation

**Code.** `_notConnected` renders no `controller.error` (`classroom_sync_page.dart:180–196`). The no-courses branch also renders no error (`160–173`). Errors appear only in the initial connect sheet or lower down the populated course list. Reconnect from the full page and failed refresh from the empty page can therefore leave the user without the reason. `_runGuard:375–386` also restores an old phase, which is not necessarily the result of the attempted operation.

**Fix:** one shared connection/recovery presentation for initial connect, reconnect, no-courses refresh, wrong account, missing permissions, offline and canceled sign-in. Keep the course list available when reconnection is needed.

### G05 — Medium: school-account help makes an incorrect universal claim

**Code + official documentation.** The connect sheet says Android keeps a school-managed account in a work profile (`classroom_sync_page.dart:67`). Work-profile requirements depend on the institution's management policy; Google's setup instructions explicitly cover signing into apps without creating one. See [Google's Android Workspace setup](https://support.google.com/a/users/answer/9370410?hl=en).

**Fix:** conditional advice: use the profile where the account is available; if the university restricts third-party apps, ask its administrator. Do not prescribe a work profile for every school account or treat all sign-in failures as profile problems.

### G06 — Low: configuration instructions contradict the running code

**Code.** `classroom_config.dart:5–12` includes a default Web OAuth client ID and six scopes, including roster access. `docs/GOOGLE_CLASSROOM_SETUP.md:3–39` describes compile-time-only configuration, says not to commit the client ID, lists five scopes, and later says archived courses must be absent. Current code includes archived courses and requests roster access for teacher names. Its QA list also promises skipped links/videos appear in details, which the adapter cannot do.

The public client ID is not a client secret; this is configuration/documentation drift, not a leaked-secret finding. Update the setup/privacy/QA contract and validate the actual Cloud project, registered signing certificates, enabled APIs and consent grants with the owner before release.

## Findings: setup, courses and subject mapping

### G07 — High: the first download has no meaningful preview or size confirmation

**Code.** `ClassroomSyncController.preview:250–259` exists but no production UI calls it. The first-download button directly calls `sync(...confirmFirstSync:true)` (`classroom_sync_page.dart:582–590`). There is no rendered list/count/size/unknown-size review between enumeration and download. `syncAll:288–292` can collect previews, but the UI supplies no per-course preview summary for them.

**Impact:** enabling a course, confirming its files and starting downloads are fragmented, and the student cannot judge what is about to be saved. The original project documentation describes a preview that this UI does not expose. The replacement flow must show a review before the first batch, with downloadable/skipped counts and honest size wording.

### G08 — Medium: selecting a destination also enables downloads

**Code.** The mapping button is present for disabled courses (`classroom_sync_page.dart:522–537`). `mapSubject:247–248` calls `setEnabled(...true)`, so choosing a subject also enables a course through another control. Archived cards receive an `isArchived` flag, but never use it: they expose the same enable and download controls as active cards, while global/background automatic work filters for ACTIVE courses.

**Fix:** destination and automatic-download preference must be separate choices. Archived access should have an explicit “save existing files” policy, rather than an inconsistent switch/mapping combination.

### G09 — Medium: pause and resume can lose the chosen destination

**Code.** Turning on a course without passing `subjectId` searches subjects by course name or creates one (`classroom_controller.dart:195–202`); it does not first reuse `linked.subjectId`. The switch does not pass a subject ID. Turning off retains the old subject, but turning back on can choose a different one. Name matching ignores semester/section, so repeated course names can silently land in the same subject. An external name over the shared subject's 120-character limit also fails automatic creation (`library_store.dart:504`) rather than offering an adjusted name.

**Fix:** resume the saved mapping; suggest a new subject only during initial setup; distinguish same-name courses using section/term, with an editable destination.

### G10 — Medium: subject download syncs only the first matching course

**Code.** Several courses may map to one subject, but `SubjectClassroomSyncRow.linkedCourse:906–911` returns `matches.first`. Its button says “Sync Classroom now” without naming that subset. The match does not filter course state.

**Impact:** a combined subject appears refreshed even though other linked courses were not checked. Sync all applicable linked courses or clearly name the one being acted on. Define how archived links participate.

### G11 — Medium: inaccessible courses disappear from management

**Code.** Repository `rememberCourses:138–145` correctly marks missing membership `INACCESSIBLE` and disables it. Controller getters show only `ACTIVE` and `ARCHIVED` (`60–64`). `_inventoryPhase` tests whether all stored courses are empty, not whether any visible course exists (`66–74`).

**Impact:** old mappings can become invisible while the page claims “Up to date” and offers Sync all. Show “No longer available” courses with their saved destination, retained-file explanation and remove/reconnect actions. Do not erase useful local files when membership ends.

### G12 — Medium: onboarding connects the account but does not finish setup

**Code/product gap.** `onboarding.dart:143–145` calls the connect sheet and then advances the onboarding step. The sheet only connects and stores inventory; course selection/mapping/first download happens later in Settings. The user is told they can choose courses but is not taken through that choice at this entry point.

**Fix:** complete the same setup flow from onboarding and Settings, or explicitly say “Connected — choose courses later” with a direct route to continue.

## Findings: downloads and local correctness

### G13 — High: valid Docs/Slides exports can be rejected by the wrong size comparison

**Probe + installed code; independently confirmed.** Drive hydration copies `File.size` (`google_classroom_clients.dart:320`). Google editor files are exported as PDF (`330–337`). `_downloadAndImport` then requires the PDF length to equal that source size (`sync_service.dart:421–425`). They are different representations. The mock used valid PDF-signature bytes with a different source size and reproduced failure with no saved material.

**Fix:** retain exact source-length/MD5 validation for binary downloads. Validate exported content separately; do not use editor-file size as exported PDF size or an exact preview estimate. Google's [file resource](https://developers.google.com/workspace/drive/api/reference/rest/v3/files) documents editor-file size, and [export](https://developers.google.com/workspace/drive/api/reference/rest/v3/files/export) returns converted bytes with its own limit. Some export sizes are inherently unknown before export.

### G14 — High: free-space checks underestimate real disk use

**Code; independently confirmed.** `sync_service.dart:248–253` reserves planned download bytes, a default amount for unknown files, and 25 MB. Import retains the downloaded `.ready` file while copying it into library storage (`435–448`; `library_store.dart:976–997`). Content-duplicate subject copies are not counted; remap repair copies run before the storage check (`sync_service.dart:214–227`, `324–327`).

**Example:** a 200 MB download with 300 MB free passes the 225 MB estimate but can need roughly 400 MB while download and local copy coexist. Three download workers can overlap. **Fix:** compute peak staging/copy requirements, count subject copies, check before remaps and unknown-size streams, and preserve actionable local-storage errors.

### G15 — High: cancellation cannot interrupt a stalled request/body

**Code; independently confirmed.** Cancel sets a flag (`sync_service.dart:69`). HTTP send/body loops have no app timeout or cancellation mechanism (`google_classroom_clients.dart:341–367`). The service checks cancellation after the download returns (`sync_service.dart:416–420`). Disconnect joins the operation before closing its HTTP transport (`classroom_controller.dart:314–320`); close joins all active futures (`sync_service.dart:485–494`).

**Impact:** a hung stream can keep the feature busy and disconnect pending indefinitely. Leaving the page also does not guarantee prompt transport shutdown. Add request/idle deadlines and real abort support, stop new work, drain already committed work and give the student an explicit “Stop downloads” action with preserved completed files.

### G16 — Medium: a passed preview is discarded and enumeration is duplicated

**Probe.** `syncCourse(plan:)` accepts a plan but drops it when calling `_leasedSync` (`sync_service.dart:143–154`); that calls `_syncCourse` without it (`179`), which previews again (`228`). The probe observed two enumerations after preview + sync. Sync All also pre-enumerates before calling this path.

Rechecking after a lease is sensible for consistency. The defect is the incomplete contract: accepted arguments are ignored, counts can change after review, and all the network work repeats. Revalidate the approved selection under the lease; if it materially changes, show the difference before a first/manual batch. Automatic future-file saving should follow a separately approved course policy.

### G17 — Medium: “downloaded” does not prove local content exists

**Probe.** Diff trusts `done` plus any non-null local ID (`sync_engine.dart:50–60`). Repair skips a missing material row (`sync_service.dart:218–219`). The probe inserted a completed remote row pointing to a missing local item: sync returned `upToDate`, performed zero downloads and left the subject empty. Existing same-subject hash matches can also be reused before checking their file bytes (`library_store.dart:1093–1101`).

**Fix:** distinguish user-deleted exclusions from broken local references/missing bytes. Offer repair/redownload for the latter without resurrecting deliberate deletions.

### G18 — Medium: metadata failures lose their useful cause

**Probe + code.** Metadata 404/403 errors become generic hydration failures (`sync_service.dart:103–110`). `recordHydrationFailure:336–361` labels a new row `failed` and tells the user to try again, regardless of permanent missing/permission causes. The 404 mock reproduced this. Download-stage errors receive a different classification.

`_request:373–389` also converts generated API exceptions to strings and regex-parsed status, losing their structured reason fields. The classifier can read JSON reasons from raw download bodies but cannot recover discarded metadata/listing reasons. Keep typed status/reason/cause throughout both stages; retry only cases that can change.

### G19 — Medium: local import problems are blamed on Google Drive

**Probe + code.** `_syncCourse` catches any download/import error and converts it through the Drive classifier (`sync_service.dart:290–309`). A size mismatch, damaged PDF, full local disk or local import failure can become “could not be downloaded from Google Drive.” `readableError` also maps `SyncHttpFailure` and `SyncUnavailable` to generic unknown failures through `AppFailure.from` (`design.dart:1112–1130`; `app_failure.dart:85–122`). The default unknown copy claims the library is untouched, although earlier batch items may already have saved successfully.

**Fix:** preserve the stage and exact safe message; show what saved and what did not. Local validation, connection, permissions, storage and Google export limits need different recovery actions.

### G20 — Medium: Sync All can abandon later courses after one course-level failure

**Code.** Controller `syncAll:285–295` has one outer operation guard and no per-course catch. Failure while enumerating/syncing one course exits the loop. The background implementation does have per-course handling (`classroom_scheduler.dart:80–103`).

**Fix:** continue independent courses for ordinary course errors, collect their results and identify the failed course. Stop globally only for account loss, user cancellation or a shared storage problem.

## Findings: content, versions and recovery

### G21 — Medium: non-Drive attachments vanish rather than showing their status

**Probe/product gap.** API field masks request only nested Drive files (`google_classroom_clients.dart:195,222,249`); `_attachments:279–280` discards everything else. A fake response with a Drive file, reading link, YouTube item and Form produced only the Drive attachment. Those omitted entries never reach “unsupported” or Sync details. Google explicitly models multiple [attachment kinds](https://developers.google.com/workspace/classroom/reference/rest/v1/Material).

**Impact:** students cannot tell whether there were no materials or Studli silently left some out. Preserve an inventory of links/videos/forms and show “Open in Classroom/Google” where offline saving is unavailable. Do not pretend these were downloaded.

### G22 — Medium: the data model loses the surrounding class context

**Product gap.** Only file identity and one source post ID/kind are stored. Post body, topic, publication date, assignment description/due date/status, source URLs and a history of occurrences are absent. No-file announcements disappear. Diff discards repeated file IDs (`sync_engine.dart:46`); schema allows only one source per file/course (`library_store.dart:55`). Local details contain only “From Google Classroom · Material/Classwork/Announcement” (`sync_service.dart:448`).

**Fix direction:** retain course → post → attachment relationships and separate them from the single local file copy. A student should be able to see why a file matters and open its source. Due dates/task integration is a product expansion to approve, not something the present importer already supports. Teacher-only courses, submission, marking and grades are outside its current capability.

### G23 — Medium: changed files have no useful next action

**Code/probe-supported existing tests; deliberate retention policy.** Remote changes are detected and old downloaded snapshots/annotations are deliberately preserved (`sync_engine.dart:52–58`; `sync_repository.dart:378–387`). The course becomes `partialFailure` with a warning (`sync_service.dart:345–353`), but there is no import-new-version, compare or acknowledge action. Reset cannot solve a deliberately deleted exclusion and is a crude workaround for ordinary updates.

**Fix:** “New version available,” separate from failures. Offer “Save new version” and “Keep this version”; retain the annotated original and mark relationships. Do not silently replace files or promise annotation transfer across changed page layouts.

### G24 — Low/medium: remote renames and removals are not reconciled visibly

**Code/product gap.** Known unchanged files only get their `error` cleared (`sync_repository.dart:370–376`); remote title/source metadata stays stale. Diff only visits currently returned attachments (`sync_engine.dart:45`), so a removed post/file has no “removed from Classroom” transition. Keeping the local copy is correct; hiding remote removal is a separate choice.

**Fix:** refresh remote metadata without overwriting a student's custom local title. Preserve local copies on remote deletion, but explain source availability. Distinguish removal from confirmed Google file deletion and from temporary listing failures.

### G25 — Medium: reset tells the user it clears exclusions when it preserves them

**Probe.** The dialog says it “clears file tombstones” (`classroom_sync_page.dart:412`). Repository reset explicitly deletes only rows with `deletedByUser=0` (`sync_repository.dart:523–526`). The tombstone probe confirmed the exclusion remains. “Tombstone” and “sync memory” are also internal terms the student should not need to understand.

**Fix:** remove this routine action from the main course controls. Provide separate plain actions: “Recheck course,” “Files you removed” → restore selected files, and an advanced reset with exact consequences. Preserve exclusions by default.

### G26 — Medium: Sync details promises retry but has no retry action

**Probe.** The status card instructs the user to open Sync details “to retry” (`classroom_sync_page.dart:649–651`). The details page is a read-only list (`826–885`); the probe confirmed no retry button. Rows show raw states such as `failed`/`done` plus text, omit course context, and do not open the source or local file. Its FutureBuilder does not subscribe to ongoing sync updates and ignores query errors, which can appear as “Nothing needs attention.”

**Fix:** an actionable Activity page with course/file context, specific next steps, retry selected/retry eligible failures, and live operation updates. Separate unsupported formats, unavailable files, changed versions and actual failures.

## Findings: status, accessibility and lifecycle

### G27 — Medium: “Up to date” is used for situations with nothing downloaded

**Probes.** All courses disabled → Sync All → `upToDate`, no last-sync time. Unsupported-only course → `upToDate`, total zero, nothing saved. `_inventoryPhase:66–74` and the default `_StatusCard:657–660` cannot express never checked, setup unfinished, intentionally paused, skipped-only or stale inventory. Stored `lastSync` is never presented in the GCR screens.

**Fix:** say exactly what happened: “Choose courses,” “Not checked yet,” “Checked just now · No new supported files,” “4 saved · 2 couldn't be saved,” or “Automatic saving paused.” “Refresh courses,” pull-to-refresh, “Sync all,” “Sync active” and “Sync now” currently overlap without a clear mental model.

### G28 — Medium: one global phase is shown as if it belonged to every course

**Code.** Expanded cards test only `controller.phase == syncing` and display the same progress on every enabled course (`classroom_sync_page.dart:549–568`). Progress has no course ID (`classroom_models.dart:196–208`). Failure count includes unavailable/hydration failures while total only counts downloads/duplicates (`sync_service.dart:264`; `classroom_models.dart:189`), so e.g. zero total with three failures is possible.

**Fix:** separate account/inventory state, current job with course ID, and persistent per-course/file outcomes. Show one global queue and a truthful course-specific status; distinguish successful, failed, skipped and remaining counts.

### G29 — Medium: some saved outcomes are not emitted to the current screen

**Probe/code.** Low storage is saved and returned, but not emitted (`sync_service.dart:253–259`); controller `sync:272–277` discards that returned result. The probe observed persisted `storageLow` while the controller remained `awaitingConfirmation`. In Sync All, previews and later course jobs can overwrite a pending confirmation phase. Collapsed cards also hide their own error/last-result text (`classroom_sync_page.dart:513–541`, `602–610`); the mock verified a stored failure is not hit-test visible.

**Fix:** derive presentation from durable per-course results and typed operation outcomes, rather than whichever progress event ran last. Put essential course state on the row before expansion.

### G30 — Medium: large text breaks the status actions

**Rendered host-layout reproduction.** At 320 × 740, 2× text, the status action `Row` at `classroom_sync_page.dart:733` overflowed 117 pixels to the right. The expanding course card was pushed out of the initially built viewport. This is an actual Flutter layout failure, not an aesthetic judgment from code.

**Fix:** responsive action layout, sensible stacking and full labels. Add the GCR screens to narrow/large-text/light/dark coverage. The unlabeled course switch also needs a clear accessible purpose; expansion needs expanded/collapsed semantics and the custom 240 ms animation should honor reduced-motion preferences (`368–394`, `488–508`). These accessibility/motion observations are code findings; TalkBack and real motion were not tested.

### G31 — Medium: the page does not keep up with external work or all failure paths

**Code.** The page owns a separate controller with an initial `load` but no store subscription/resume reload (`classroom_sync_page.dart:120–134`). Subject download owns another controller (`925`), and background work owns another store/engine. `LibraryStore.refreshSettings` notifies the general store (`394–423`), but this GCR page listens to its controller only. Background diagnostics are written but not surfaced in GCR UI. `waitingForWifi` exists in the enum/copy but no production code sets it. “Every 6 hours” sounds exact although Android scheduling is constrained and inexact; see [WorkManager scheduling](https://developer.android.com/develop/background-work/background-tasks/persistent/getting-started/define-work).

Also, disconnect awaits scheduler cancellation before its protected session-disconnect/local-cleanup block (`classroom_controller.dart:320–329`); a scheduler exception can bypass local cleanup and leave `_shuttingDown` set. That is an untested error path, not a claim that cancellation routinely fails on devices.

**Fix:** a shared observable job/account source, durable refresh on resume, honest “automatic checks when Android allows,” explicit manual-network policy, and finally-protected local disconnect cleanup. Treat network waiting, OS deferral and consent as distinct states.

### G32 — Low/medium: unnecessary repeated work and missing scale coverage

**Code.** Course listing starts teacher requests for every returned course at once (`google_classroom_clients.dart:153–175`), includes archived courses on every refresh, and silently ignores all teacher-query errors. Attachment metadata is hydrated before file-ID deduplication (`sync_service.dart:93`; diff `46`). Every sync enumerates all three post collections and known attachments; there is no persistent incremental checkpoint. `ListView(children:)` constructs course rows and subject picker options eagerly. A large university account, repeated course packs and large subjects need performance measurement.

**Fix:** deduplicate before hydration, bound enrichment, cache nonessential teacher data and build long lists lazily. Add a measured incremental strategy with periodic full reconciliation; do not rely only on timestamps in a way that misses deletions. Remove the unused auth-extension dependency only during an approved cleanup after checking platform dependency consequences. These are scaling/maintenance improvements; no device performance numbers are claimed.

## What works and should be preserved

The earlier remediation introduced meaningful protections. This review does not recommend throwing them away:

- API collection pagination; ACTIVE and ARCHIVED inventory; student filtering.
- Read-only scopes and one-way behavior: no submission, mutation or upload calls found in the GCR runtime path.
- Per-course durable leases and heartbeat; storage coordination across engines; account epoch checks.
- Bounded download/hydration concurrency and bounded retries; per-file download failure isolation.
- Temporary download files, nonempty/signature/hash checks, and commit validation.
- Local duplicate detection; ensuring a matching file actually reaches the mapped subject.
- User-deletion exclusions and Undo behavior; late producers cannot normally resurrect a tombstoned row.
- Preserving downloaded files when Google access ends or remote files change.
- Merge restore retains GCR courses/remote memory; replace restore resets account linkage. Credentials are not portable backup data.

Some policies still need an explicit contract: copies into another subject use additional physical storage; remapping preserves old files and can create new subject copies; manually moving a managed file can be followed by a sync copy back into the course's destination; reset/disconnect have different exclusion effects. The proposal makes these consequences visible instead of silently changing them.

## Coverage gaps and release tests

The current 198-test suite covers useful pure diffing, retries, account epochs, leases, membership, remapping, shutdown, token retry and restore behavior. Its passing result did not cover the visible first-download review, native headless sign-in, PDF export-size mismatch, actionless details page or GCR large-text overflow. Most native/session behavior is substituted with fakes; no GCR-specific `testWidgets` cases were found in the pre-existing default suite.

Before a rebuilt GCR can be approved as working, verify:

| Area | Required evidence |
|---|---|
| Real accounts | Personal + university accounts; account shown correctly; wrong account; declined/missing scopes; university third-party restrictions |
| Background | Fresh process, screen closed, real noninteractive authorization; metered/unmetered; revoked grant; constrained/delayed jobs; no false reconnect |
| Content | Multiple API pages; Drive file, Docs, Slides, optional Sheets export, links, video, Forms, unsupported Office/ZIP; repeated attachments; no-file posts |
| Initial setup | Select courses → destination suggestions → real review → approve → download; cancel at each step; later first downloads from subject and global entry points |
| Local safety | True peak free-space faults; unknown-size streams; checksum/signature failures; stop/hung connection; app kill and resume; no partial material |
| Courses | Same-name sections/semesters; mapping pause/resume; many-to-one subject; archive/inaccessible; unenrol/re-enrol; long names; course failure does not block others |
| Versions/deletion | Remote edits and removals; explicit new-version action; local rename/move; delete/Undo; excluded-file restore; missing local data repair |
| Account/backup | Fresh-process disconnect revocation; offline disconnect; account switch; merge/replace during work; legacy unknown identity must not silently adopt a different account |
| UI | Emulator-5554, isolated mock/test storage or disposable AVD; light/dark; 320-width/large text; TalkBack; loading/empty/offline/error; back/stop/retry; reduced motion and actual temporal inspection |

Use an isolated package/AVD for deployment-based mock testing; the repository README records prior integration deployment data loss. Do not run fixture resets, account switching or destructive integration deployment on the owner's normal QA library. For visual captures after approved UI changes, use the repository's binary-safe `adb shell screencap` + `adb pull` procedure and inspect the resulting images. No GCR visual completion is claimed here.

## Approval boundary

The review artifacts and isolated probes are complete. The proposed redesign, bug fixes, data-model migration, new content inventory and native authorization work remain unimplemented pending the owner's approval of [the concrete proposal](GCR_REDESIGN_PROPOSAL_2026-10-22.md). Live Google/Cloud-console and unattended device outcomes remain unverified, as listed above.
