# Google Classroom rebuild — delivery and verification

The owner approved the redesign and requested mock testing only. The original [review](GCR_REVIEW_2026-10-22.md) records the old behavior; it is historical, not the status of this implementation. The [implementation contract](GCR_IMPLEMENTATION_PLAN.md) describes the approved behavior.

## Student experience

Connect → choose courses → review actual files, destination and sizes → Save → results. Checking and downloading are separate. Automatic saving is optional per course after its first approved save. Settings and onboarding use the same hub. The Library and linked subjects expose entry points.

The hub identifies the connected email and shows each course's destination, saved/pending/attention counts and checked time. Archived and inaccessible courses remain understandable. Course material keeps source descriptions, post links, dates, topics, due dates, unsupported attachments and announcements. Activity separates current problems from durable save/failure history. Files can be retried individually, explicitly restored after deletion, or saved as a new version. Earlier copies retain their own bookmarks and appear under Saved versions with saved dates.

## Finding map

| Original findings | Implementation |
|---|---|
| G01–G06, account/configuration | Account-bound noninteractive native token request, identity verification, connected email, explicit account controls, conditional university help and corrected setup guide. Live Google authorization/revocation remains externally unverified. |
| G07–G12, setup/mapping | Course selection and batch review, explicit Save, independent destination/enabled/automatic preferences, preserved paused mappings, all linked courses checked, inaccessible/archived states, shared onboarding hub. |
| G13–G20, download reliability | Correct editor-export size handling, peak-copy space allowance and final-copy recheck, abortable downloads/idle timeout, reviewed-batch fingerprint revalidation, local-file validation and identity-safe repair, actionable Drive/local errors, per-course batch continuation. |
| G21–G26, inventory/recovery | Durable posts/occurrences, links/Forms/videos/unsupported states, source removal/rename context, new-version and keep-current actions, retained old material identities, explicit removed-file restoration, individual retry. Misleading routine reset UI removed. |
| G27–G31, status/UI | Course-specific progress/results, accurate manual-check versus saved wording, store/resume refresh, error visibility, interrupted-job recovery, wrapped actions, shared controller lifetime and cancellation propagation. |
| G32, scale/repeated work | Unique Drive hydration per file, all source occurrences retained, bounded teacher lookups with timeouts, latest 250 Activity events displayed, course/material search, current-plan revalidation and lease ownership. Large real university inventories still require owner testing. |

## Preservation and backend

Schema v9 is additive. Existing material IDs, physical file ownership, bookmarks and deletion exclusions remain. New tables store posts, occurrences, saved-version references and Activity events. Generation cloning includes the durable tables; portable backup replacement clears the connected account. Known account ownership migrates; unknown legacy mappings require explicit reselection after reconnect.

Course leases cover preview publication, per-file actions and save state. A competing foreground/background operation cannot invalidate another lease or overwrite its running status. Mapping validates space and copies before committing destination and pointers transactionally. A missing file only repairs an existing material identity when the downloaded SHA-256 matches the old content; different bytes get a new material. Saved snapshot revision metadata stays separate from latest remote metadata.

Independent implementation reviews identified and led to fixes for stale preview publication, lease theft/status overwrite, cancellation across courses, remapping commits, legacy account adoption, missing-byte identity repair, duplicate revision fingerprints and missing version-history links. The final reviewer found no remaining serious code blocker. This is not a claim of zero defects.

## Verification record

The baseline capture was skipped as requested. Mock adapters are confined to `tool/` and tests. Android QA used the separate `app.studylibrary.study_library.gcrqa` package and its own storage; package identity was verified with aapt before every installation. The normal app was not replaced or reset.

- Final full Flutter suite: 222 passed, including the result-screen recovery action.
- Native Android `:app:testDebugUnitTest`: 15 passed, zero failures/errors.
- Final `flutter analyze --no-pub`: zero issues. Final `flutter build apk --debug --no-pub -t lib/main.dart`: successful; aapt confirmed the normal application ID. The normal APK was not installed over the user's app.
- New tests cover API pagination/context, native account-bound authorization, editor exports, space checks, manual checks without download, file repair/bookmarks, revisions/history, exclusions, stale review, competing leases, interrupted jobs, mapping preservation, and actual screen navigation at normal/170% text. The expanded widget journey exercises Review → Save → partial result → Done → Activity with real SQLite/import code and fake network boundaries.
- A full-suite failure exposed an old v4 database without Classroom base tables. The migration now creates those tables before adding hub fields; the targeted old-database test passed afterward.
- The expanded widget journey exposed notifications during route construction. Initial course refresh/review now starts after the first frame. Host asynchronous IO is awaited with bounded pumping rather than assuming a fixed short delay proves completion.

## Emulator screen inventory

Android emulator-5554, 1080×2400 physical pixels (approximately 411×914 logical), system font 1.0 and 1.7. Captures used on-device screencap followed by adb pull and were opened for pixel inspection. Inspected home, course, batch review, save progress/partial result, Activity, course selection/search/keyboard, light and dark appearances, and enlarged-text review. Final screenshots are in `screenshots/gcr-*.png`; only explicitly recorded captures represent inspected states. Device font/night settings were restored to 1.0/no.

No custom motion/performance claim is made from still screenshots. The QA build uses standard app route/button behavior.

## Owner's remaining real-account check

As requested, the owner will test the university account later: consent/account identity, university restrictions, real Drive exports/permissions, process restart/revocation, and unattended WorkManager authorization on unmetered connectivity. Mock testing does not prove these Google/native service boundaries. The Cloud project, signing certificate registrations and release consent configuration also need owner verification before public release.
