# Backend and Android runtime review — 2026-10-24

## Verdict and evidence boundary

The current backend is not ready to be described as reliable in Android background operation. One P1 wiring defect prevents both headless timetable replenishment and Classroom automatic downloads. Fourteen P2 findings affect notifications, resource use, storage retention and sync correctness. This was a review, not a repair session: production Dart/Kotlin/configuration was not edited.

Reviewed the current working tree, including existing owner edits, rather than only committed HEAD. Three independent source reviews covered sync/auth, storage/backup and indexing/lifecycle. Native scheduling, notification and widget paths were reviewed separately. Source-confirmed findings below describe deterministic code paths; they are not claims that every failure was reproduced on the emulator.

There is no project-owned hosted API/server, Firebase/FCM integration, push delivery pipeline, analytics service or crash-reporting backend in the reviewed implementation. Google Classroom/Drive are optional external services. No server-side deployment, Google Cloud consent settings, production signing certificate or Play Console telemetry was available for inspection.

## Architecture and coverage inventory

| Area | Current implementation and audit scope |
|---|---|
| Startup/lifecycle | `main.dart`, opening/bootstrap, store/indexer ownership, LibraryShell lifecycle, restoration and platform dispatch |
| Durable storage | SQLite migrations/WAL/foreign keys, subjects/materials/notes/pages/tokens/provenance, exams and timetable, settings merging, generation publication, cross-engine SQLite mutex |
| Imports/sharing | Native file/folder pickers, incoming staging/persisted share queue, file identity/hash/size checks, duplicate/relink/copy, soft deletion/purge, outgoing FileProvider and external intents |
| Search/indexing | Serial background queue within the foreground engine, PDF text, bundled Latin ML Kit OCR, per-page outcomes/retries, startup recovery, reader-assisted extraction, ranking/snippets, PDF Find and document ownership |
| Backup/recovery | Plain ZIP and passphrase AES-GCM archives, KDF/framing, manifest/hash/path/size validation, export verification, merge/replacement into new generation, recovery copies, native destination verification |
| Google authentication | Native Google Sign-In, read-only scopes, account/email and profile binding, token acquisition/renewal/invalidation, disconnect/account epochs |
| Classroom | Paginated courses/teachers/topics/materials/coursework/announcements, metadata hydration, inventory reconciliation, tombstones, versions/duplicates, auto-save/first-save rules, course leases/heartbeats |
| Drive/network | Streaming downloads/PDF exports, three-worker pool, request/inactivity timeouts, retries/cancellation and free-space budgeting |
| Android workers | Six-hour unmetered Classroom task with battery/storage constraints; twelve-hour timetable refresh; independently opened stores and worker cleanup |
| Class notifications | Up to 250 dated alarms over a 32-day horizon, exact/inexact idle-capable scheduling, permission/settings, channel/chime, start-time snooze/skip, reboot/update/clock/timezone restoration |
| Backup notifications | Native weekly/monthly non-wakeup alarm, boot registration, notification tap routing; reminder to create a manual backup, not an automatic backup job |
| Widgets | Five native providers, bounded JSON snapshots, debounced/single-flight Flutter publication, native rendering, clock/boundary refresh alarms, no continuous Flutter service required |
| Android/security/release | Main and variant manifests, exported surfaces/deep-link validation, immutable PendingIntents, scoped FileProvider, no broad storage permission, automatic backup/device-transfer exclusions, signing guard, dependencies and CI gates |

## Findings

### BA01 — P1: Application-only platform channel breaks headless workers

`MainActivity.kt:166` is the only registration of `study_library/platform`. WorkManager creates its own application-context FlutterEngine; `MainActivity.configureFlutterEngine` never runs for that engine. Generated plugin registration does not register this custom Activity channel.

* Timetable dispatcher (`classroom_scheduler.dart:30`) calls `refreshTimetableReminders`, which invokes the absent `timetableReminders` method (`timetable_reminders.dart:45`, `platform_bridge.dart:51`). MissingPluginException returns false through the dispatcher, causing retry instead of replenishing the alarm plan. Widget refresh after this call is skipped too. Foreground alarm plans eventually expire if the user does not reopen the app.
* Classroom can fetch inventory, but every course download/import reaches `PlatformBridge.freeSpace` (`sync_service.dart:348`, `platform_bridge.dart:102`). Its handler exists only at `MainActivity.kt:316`, so headless automatic saving fails before file imports and is treated as transient.

Move application-context operations into a proper FlutterPlugin registered with every engine. Keep permission dialogs/pickers Activity-bound. Add a real headless-engine integration test for both tasks, including app process death. This defect was independently confirmed against installed `workmanager_android` worker source; no destructive integration deployment was made on the normal library.

### BA02 — P2: Oversized files waste repeated downloads

`sync_engine.dart:72` admits supported/downloadable metadata without rejecting a known size above 250 MiB. `google_classroom_clients.dart:547` rejects only after receiving more than that amount. `sync_service.dart:465` records the local hard-limit failure as ordinary failed; `classroom_scheduler.dart:97` retries failed rows. A large PDF/image can consume another 250 MiB on each attempted sync. Foreground is affected today; BA01 currently blocks the recurring headless transfer path.

Reject known oversized metadata before GET and record a permanent size-limit outcome. Retain a streaming byte limit for unknown/misreported sizes and avoid retrying an unchanged permanently unsupported file.

### BA03 — P2: Generations and abandoned temporary jobs have no bounded reclamation

`library_store.dart:243` explicitly retains generations and all job temporaries. `backup_service.dart:254` clones the database/files for merge; publication near `:608` does not retire old generations. Classroom transfers create `temporary/classroom-UUID` jobs (`sync_service.dart:580`) and clean only in Dart finally (`:682`). OS process death/worker-engine destruction need not execute that finally. Interrupted encrypted preview/restore can likewise leave private plaintext temporaries. Repeated operations can grow app-private disk indefinitely.

Add durable job ownership, reader leases, safe abandoned-job recovery and bounded rollback-generation retention. Do not use blind age-only deletion. The present emulator has an approximately 296 KiB active generation and 296 KiB recovery copy; its temporary directory was empty. Large accumulation was not reproduced there.

### BA04 — P2: Successful relink leaves the old binary orphaned

`library_store.dart:1031–1068` replaces `fileId` and commits but does not retire the previous existing binary. Failure cleanup only removes new files; later purge looks up only the current file ID. Repeated relinking can retain up to the file-size cap per replacement. Reclaim the old binary after successful commit and release of any reader references; test both live-reader and rollback cases.

### BA05 — P2: Incoming cleanup can erase a still-pending share

`MainActivity.kt:475` deletes incoming files older than seven days without consulting the persisted share queue written near `:383`. `pendingShares` continues returning those old paths. Leave a share pending for seven days, then pick/share another file: the staged pending copy is deleted and import fails. Protect queued paths or expire queue and staged data together with an explicit recoverable state.

### BA06 — P2: Backup crypto occupies the UI isolate

`backup_service.dart:146,193` invokes encrypt/decrypt directly, while only archive processing is sent through `Isolate.run`. Chunk calls at `backup_crypto.dart:225,321` use the installed cryptography package's synchronous pure-Dart AES implementation internally. A reviewer host probe of the actual implementation took 5.830 seconds for 8 MiB, with a maximum event-loop pause of 615 ms. Those numbers are host evidence, not Android benchmarks.

Move the complete crypto operation into a worker isolate/native implementation, preserving progress, cancellation and authenticated framing. Verify frame times on Android with large encrypted archives.

### BA07 — P2: Obsolete library searches continue using resources

`search_page.dart:191` starts uncancellable engine work; the epoch check at `:212` only suppresses publication. `search_engine.dart:22,74,119` continues term expansion/SQL/ranking/page-text reads, with the requested result limit applied at `:233`. Slow successive searches can overlap even after tab changes/backgrounding. Add cooperative cancellation and latest-query-wins execution, stop on inactive lifecycle, and rank before loading all snippet text. Existing row caps do not provide a total text-byte budget.

### BA08 — P2: Reader Find continues after backgrounding

`reader_page.dart:706` persists progress on lifecycle changes but does not stop find timers, native search or indexed scans. `:838` starts native full-document search and `:846` scans indexed pages. Installed pdfrx cancels its page loop only when its search session resets. Pressing Home during a long search therefore leaves work running. Invalidate/reset both search paths on leaving resumed state and restart the active query on resume.

### BA09 — P2: Reader extraction bypasses the global concurrency limit

`indexer.dart:258` checks duplicate material IDs and closure but bypasses the normal queue's global running/startup gate. `reader_page.dart:1138` automatically invokes it for failed PDFs. Opening and leaving several distinct large/locked documents can retain multiple extraction jobs/documents alongside the serial queue. Route all extraction through one bounded scheduler; make pause/cancel and reader ownership explicit. Retaining a document prevents premature disposal but does not bound total concurrency.

### BA10 — P2: Refresh cancels “Remind at start”

`ClassReminder.kt:29–37` schedules the start-time alarm without persisting snooze state. `timetable_repository.dart:188` omits occurrences whose original lead-time trigger has passed. A resume-triggered sync (`library_shell.dart:359`) then removes that ID and `ClassReminder.kt:97` cancels its alarm; `:193` would also reject delivery after membership removal. Reboot restoration also knows only the original lead alarm. Persist the pending start reminder independently and preserve it through refresh/reboot until start or explicit cancellation. Test snooze → reopen → Home → start, and snooze → reboot.

### BA11 — P2: Reboot restarts the entire backup reminder interval

`BackupReminder.kt:18,30,40` suppresses boot-time display but schedules a fresh now+7/30 days. Regular reboots before that interval can postpone the reminder forever. Persist the next due time and re-arm that deadline at boot; advance the cadence only after delivery or the defined backup-completion action. Non-wakeup/inexact delivery is acceptable for this reminder but must not erase its due date.

### BA12 — P2: Delayed class alerts can be stale and misleading

`ClassReminder.kt:189–200` checks ID membership and global notification enablement, but never expires a delivered alarm against current class time. It always says the configured lead time remains. Inexact fallback/Doze-delayed delivery can announce “Starts in 15 min” after the class has started or ended. Carry the occurrence end/deadline, suppress expired reminders and compute wording from actual remaining time. Test intentionally late delivery; do not assume exact alarms are an unconditional timing guarantee.

### BA13 — P2: Reminder test reports success for a blocked channel

`ClassReminder.kt:135–154` checks global `areNotificationsEnabled`, calls notify and returns true. Android can block `classes-v2` independently; notify can return normally without visible delivery. Permission status at `MainActivity.kt:243` also checks only the app-wide switch. Inspect channel importance/block state and offer channel settings; distinguish posted from verified visible/audible delivery. User settings/DND can suppress sound even on an otherwise enabled channel.

### BA14 — P2: Topics API lacks its required OAuth scope

`classroom_config.dart:19–26` omits `classroom.topics.readonly`; `google_classroom_clients.dart:262` calls topics.list and silently discards permission failure near `:276`. A user granting exactly the requested scopes cannot receive topic names. Add the read-only scope with a consent/reconnection migration or remove this fetch/feature. Mocked successful topic responses do not exercise real consent.

### BA15 — P2: Sync has no total worker execution budget/checkpoint

`classroom_scheduler.dart:84` processes all eligible courses; `sync_service.dart:154` hydrates the whole course before downloads. The stream timeout near `google_classroom_clients.dart:545` is an inactivity timeout, not a whole-transfer deadline. Large/slow inventories can exhaust normal worker runtime and repeatedly restart enumeration. Add bounded batches, durable cursors and a deadline margin before OS stop. Source-confirmed resilience gap; ten-minute exhaustion was not reproduced on the emulator. BA01 must be repaired before measuring the full background import path.

## Additional risks and safeguards

* Export holds the storage mutex through hashing/archive/verification/crypto (`backup_service.dart:58`). Other engines retry coordinator acquisition every 25 ms for up to two minutes (`storage_coordinator.dart:40`). Large exports can delay writes and make workers fail; stage a consistent snapshot under ownership and release before expensive processing.
* Metadata/list request `Future.timeout` does not itself cancel the underlying transport; retries may overlap old requests. Activity history reads are limited, but writes have no retention policy. Profile and bound both as data grows.
* The twelve-hour timetable task registers even with an empty timetable/disabled reminders. Once BA01 is fixed, avoid unnecessary engine/store startup when there is no scheduled work. Classroom should cancel its periodic task when no enabled auto-save courses remain.
* Exact-alarm grant/revocation recovery needs tests. There is no exact-alarm permission-state broadcast receiver; revocation deletes scheduled exact alarms, so robust replenishment/reconciliation matters. Foreground resume currently resyncs. A force-stopped/restricted app cannot promise ordinary alarm/worker behavior; do not solve this with an always-running service.
* Native OCR/extraction calls lack a total deadline; a hung native operation can block the serial queue/shutdown. No native hang was reproduced. OCR is bundled Latin recognition; Urdu/Arabic scanned text is outside this implementation's capability.
* Widgets use non-wakeup, inexact boundary alarms plus platform periodic refresh. This is battery-conscious and can show delayed minute/countdown updates while idle; no always-on Flutter worker is present. Snapshot expiry has a bounded horizon, so BA01 also undermines long-unopened widget freshness.
* Source safeguards include cross-engine write ownership, stale-generation mutation rejection, transactional restore publication, archive/path/hash limits, authenticated crypto framing/KDF limits, account binding/epochs, course leases, streamed downloads, bounded normal OCR rendering, startup indexing recovery, explicit normal-path PDF/recognizer/image cleanup, debounced single-flight widget publication and immutable PendingIntents.
* Android auto-backup/device transfer is excluded. Portable backups omit account credentials. Outgoing FileProvider exposes only `cache/outgoing`. These controls were inspected, not penetration-tested. App-private retained plaintext remains relevant to BA03; encryption of an exported archive does not encrypt the local library.
* Native Gradle dependencies, PDFium binaries and their security advisories need a separate complete scan. “No Pub advisories” does not certify those artifacts or production OAuth configuration.

## Verification and measurements

* `flutter analyze`: **0 issues**, observed exit 0.
* Full `flutter test --reporter expanded`: **268 passed**, observed exit 0. Benign SVG metadata warning remains in output. Log: `build/backend-audit-flutter-test.log`.
* Hosted dependency OSV query: **114 packages**, no reported advisories, observed exit 0. Dated report: `build/diagnostics/dependency-advisories.json`.
* Native `:app:testDebugUnitTest`: **BUILD SUCCESSFUL**, observed exit 0 in 4m32s; fresh XML reports contain **15 tests**, zero failures/errors (3 contract + 12 widget logic). Log: `build/backend-audit-native-test.log`. Gradle/Kotlin/plugin compatibility and SDK XML warnings remain; these are not silent passes on future toolchain upgrades.
* Emulator: `emulator-5554`, Android API 35, installed Studli 1.0.0+3 targeting API 36. This was the existing debug installation; no APK deployment or seeded integration test was performed. It is not proof that every installed binary byte matches current source.
* Existing device state: empty library, notification permission denied (`POST_NOTIFICATION: ignore`), stored reminder plan empty, no running app services, one delayed WorkManager job observed, airplane indicator visible. No live Google-account journey was exercised.
* After Home: initial top sample 10.2% CPU, later sample 0.0% CPU after a 15-second delay; RSS approximately 464–465 MiB, successful PSS sample 368,415 KiB. Initial meminfo timed out. Debug/x86 emulator snapshots do not establish a leak, release RAM budget or battery drain; the zero CPU sample only shows this idle state settled. Several CPU seconds elapsed during the transition, so this was not a sustained-zero measurement.
* Restored the Activity to the foreground. Captured via shell screencap + adb pull and inspected `screenshots/backend-audit-current-2026-10-24.png`: existing empty dark Library. No UI changes; visible strings removed: **0**. Narrow/large-text UI QA is not applicable to this review-only session.
* Diagnostics retained under `build/diagnostics/backend-review-2026-10-24/` include alarm/job state, appops and the initial meminfo timeout. Runtime sampling outputs are recorded in this session; no battery statistics were reset.
* Independent reviewers' extra scoped Flutter attempts were blocked before execution by the shared sqlite3 DLL lock while the root full suite ran; those attempts are not counted as test failures or passes.

## Required regression and device matrix

First add real headless-engine tests for BA01. Then exercise notifications enabled/denied/channel-blocked, exact access granted/denied/revoked, screen off/Doze, reboot/update/timezone/clock changes, late alarms, snooze across resume/reboot and backup cadence across reboot. Use a disposable AVD clone for deployment/process-death tests so the normal QA library is preserved.

For resource evidence, use release/profile builds on physical Android devices (including Samsung/Xiaomi if supported): sustained CPU/wakeups/network bytes under idle, repeated query/reader churn, several large scanned PDFs, long Classroom inventories, >250 MiB files, low storage and interrupted encrypted restore. Record Perfetto/frame timing, memory growth over repeated operations, WorkManager stop/retry reasons, temporary-file recovery and notification post timestamps. Real Google consent/revocation, managed-account policy, production signing and Play delivery remain external checks. Passing unit tests does not close these gaps.

Recommended repair order: BA01; BA10–13 notification correctness; BA02/03/15 background resource limits; BA06–09 CPU/concurrency; BA04/05 storage ownership; BA14 consent scope. Re-run the full suite and actual Android journeys after repair.

## Authoritative platform references

* [Android alarm scheduling and exact-alarm permission lifecycle](https://developer.android.com/develop/background-work/services/alarms) — inexact timing, reboot re-arming and permission recovery support BA10–12 and the device matrix.
* [Android notification channels](https://developer.android.com/develop/ui/compose/notifications/channels) — users control channel behavior independently, supporting BA13.
* [WorkManager execution management](https://developer.android.com/develop/background-work/background-tasks/persistent/how-to/manage-work) — worker stopping/runtime constraints support BA15.
* [Classroom topics.list authorization](https://developers.google.com/workspace/classroom/reference/rest/v1/courses.topics/list) — required topic scope supports BA14.
