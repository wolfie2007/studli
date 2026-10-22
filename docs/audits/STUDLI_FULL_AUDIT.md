# Studli — comprehensive technical audit and remediation specification

Audit date: 2026-10-21 (Asia/Karachi). Repository: `D:\APP`, branch `main`, baseline commit `c4fbc30`. Scope: audit and specification only. No application source, dependencies, schema or migration was changed.

## 1. Executive assessment

Studli has substantial working functionality and useful regression tests, but its engineering maturity is uneven. Local CRUD, archive validation and basic search have reasonable defensive implementation. Cross-feature integrity, asynchronous ownership, native projections, authentication renewal and unattended operation are significantly less mature. The application should not yet be treated as a reliably recoverable, unattended personal document system.

The most serious confirmed defect is that **even a merge restore loses existing exam records and Classroom course/link/tombstone state**. An independent temporary diagnostic reproduced this through the actual backup service. Another actual-code diagnostic confirmed that a second store's single-setting write discards a foreground setting because both stores rewrite a cached JSON map. The existing green suite does not catch either problem.

Other high-impact problems include generation changes without a worker coordination protocol; stale identity and metadata during relink; reader recovery depending on indexing timing; inaccessible token renewal; metadata failures reported as successful sync; date/weekday confusion preventing class cancellation; finite reminder schedules that expire without reopening the app; and widget recurrence that disagrees with the timetable.

Baseline: `flutter analyze` passed with zero issues; `flutter test --coverage` passed all 131 tests. Reported Dart line coverage was **6,893 / 13,193 = 52.2%** across 53 files. This is execution coverage, not correctness or branch coverage. Critical gaps include sync service 0%, deep-link router 0%, exam repository/editor 0%, import UI 1.3%, and indexer 13.3%. The initial native unit-test command failed before compilation with a Gradle loopback error; retrying with the repository Java temporary-directory options passed all nine Kotlin tests. Device evidence is recorded separately below; historical screenshots and project-state claims are not verification of this checkout.

The register contains 13 High, 23 Medium and 2 Low entries, including explicitly labeled intentional limitations and unmeasured concurrency risks. No Critical finding is asserted: there is no demonstrated remotely exploitable compromise or universal unrecoverable corruption. High findings concern credible data loss, stale study material, broken recovery or missed reminders. Medium findings have narrower functional impact or establish missing concurrency invariants; Low findings concern accuracy of feedback and documentation. A source-confirmed defect is not necessarily device-reproduced. Each entry states its evidence level.

### Read this report as an implementation contract

The register identifies priority and ownership; the numbered specifications contain the implementation and regression contract. Do not implement the roadmap by mass-replacing architecture or upgrading dependencies. Preserve working behavior, add failure-oriented tests, and introduce transaction/event/job boundaries before splitting large files. Product decisions explicitly called out below must be settled before changing their user-facing semantics.

## 2. Repository architecture and critical paths

### 2.1 Actual inventory and boundaries

The tracked inventory contained 1,393 files, including assets, screenshots and reference material. Runtime Dart comprises 53 files: `main.dart`; eight core files; ten Classroom files; seven timetable files; three exam files; three service files; and 21 UI files. This inventory is more current than the file map in `PROJECT_STATE.md`: the actual indexer is `core/indexer.dart`, there is a separate `search_engine.dart` and `backup_service.dart`, and the current navigation is `ui/nav_bar.dart`.

| Area | Actual responsibility and dependencies | Architectural assessment |
|---|---|---|
| `lib/main.dart` | Flutter bootstrap, font licenses, opening `LibraryStore`, creating indexer, themes/settings | Startup ownership is implicit; partially opened resources lack a uniform shutdown owner. |
| `core/library_store.dart` (1,201 lines) | Schema/migrations, settings/profile caches, file generations, import validation, hashing, PDF/image validation, CRUD, metadata tokens, trash, notifications | Persistence, platform rendering and feature schema are coupled. Public `db`, `generation`, mutable maps and lock allow callers to bypass invariants. |
| `core/models.dart` | Map-backed entities, validation, normalization/tokenization, snippets, typo distance | Small reusable functions, but entities are not deeply immutable or schema-safe despite the project-state description. |
| `core/indexer.dart` | Lifecycle observer, queue, PDF text extraction/rendering, Latin ML Kit OCR, page/token writes and progress | Some generation/file identity checks exist; no shared worker lease, injectable extractor or typed per-page failure result. |
| `core/search_engine.dart` | Custom SQL token index, prefix/infix/fuzzy expansion, ranking, phrase filtering, snippets | This is **not SQLite FTS**. Bounded candidate scans intentionally trade recall for limits; fuzzy scoring uses an isolate, most resolution still runs on UI isolate. |
| `core/backup_service.dart`, `backup_crypto.dart` | Portable ZIP, checksums, staging/merge/replace, pointer publication; optional chunked passphrase encryption | Good archive defenses; backup completeness is manually enumerated and has already drifted from schema. |
| `features/classroom_sync/*` | Auth session, API adapters, diff/retry, local course/item state, sync service, Workmanager and page controller | Best separated feature, but services depend on concrete global store and operation ownership stops at controller boundaries. |
| `features/timetable/*` | Terms/classes/overrides/breaks, CSV, occurrence calculation, reminders and editor | Shared occurrence function is useful; date contracts and atomic multi-day editing are inconsistent. |
| `features/exams/*` | Lazy schema, CRUD, modal editor | Separate feature was not integrated into migrations/backup/events or ordinary creation navigation. |
| `services/*` | Deep links, widget projection and debounced platform publication | Cross-language DTO/URI contracts are hand-maintained and disagree with producers/consumers. |
| `ui/library_shell.dart` (2,810 lines) | Root tabs, restoration, deep links, incoming shares, resume, reminders, subject and material UI, filtering/selection | Multiple unrelated lifecycles and data ownership responsibilities in one file; difficult to test independently. |
| `ui/reader_page.dart`, `note_editor.dart`, `import_page.dart`, `backup_pages.dart`, `search_page.dart` | UI plus direct SQL, filesystem and command orchestration | UI bypasses service boundaries. Main search has request epochs, but reader find and other asynchronous paths do not consistently do so. |
| `ui/design.dart`, `motion.dart`, `nav_bar.dart`, art/icon widgets | Theme, shared controls, gesture/spring implementation, artwork | Mostly presentation; design helpers also depend on store/auth/error types. Complexity alone is not evidence of jank. |
| Android Kotlin | `MainActivity`, import/export/share bridge, alarms, five widget providers/renderers, clock/deep links | Important application behavior lives outside Dart analysis and the ordinary Flutter suite. |
| Tests/tooling | 22 Dart test files, seven integration files, driver, Kotlin unit test, Python QA/profile/fixture scripts | Good local tests; native/device checks and data migration contracts are not automated in tracked CI. |

Counts above distinguish folders by actual tracked filenames; decorative assets, reference images and historical recordings are not executable modules. No iOS, web, macOS, Linux or Windows application runner was found: current supported implementation is Android, regardless of broader platform claims in project state. Android manifest minimum supported runtime comes from Gradle `minSdk=26`, not the stated Android 14+ target.

### 2.2 Dependency and state map

```mermaid
flowchart TD
  Boot[main / bootstrap] --> Store[LibraryStore / SQLite / files]
  Boot --> Indexer[LibraryIndexer]
  Boot --> Shell[ColdLaunch / LibraryShell]
  Shell --> UI[Reader / Note / Import / Search / Backup]
  UI --> Store
  UI --> Indexer
  UI --> Search[SearchEngine]
  UI --> Backup[BackupService]
  Search --> Store
  Backup --> Store
  Indexer --> Store
  Shell --> Features[Timetable / Exams / Classroom controllers]
  Features --> Store
  Features --> Native[PlatformBridge / Android]
  Store --> Events[Global + subjects + timetable + per-item notifiers]
  Events --> Shell
  Shell --> Widgets[WidgetSync / snapshot builder]
  Widgets --> Store
  Widgets --> Native
  Worker[Workmanager / separate store and service] --> Store
  Worker --> Google[Google Sign-In / Classroom / Drive]
  Features --> Google
```

This is a component map, not a claim that all arrows cross an interface. Most persistence calls use concrete `LibraryStore`; only some sync dependencies have gateways. `changed()` broadcasts global, subject and timetable notifications (`library_store.dart:118–122`), while reader state subscribes to per-item notifications. `updateItem` uses targeted notification for page/opened updates; relink uses only global notification. Background store instances have their own caches/notifiers and cannot notify foreground listeners directly. That mismatch is a correctness issue, not merely naming style.

Targeted import inspection found no demonstrated circular module dependency requiring a separate cycle finding. There is substantial outward dependency leakage: core persistence imports Flutter rendering/pdfrx, and UI performs SQL. Do not describe the present design as a pure domain/repository architecture.

### 2.3 Startup and storage

1. `main.dart:17–35` initializes Flutter, registers licenses, warms brand data without waiting, and calls `runApp`.
2. `_boot` opens support-directory `library`, creates `LibraryIndexer(startupDeferred: true)`, then hands store/indexer to app (`main.dart:61–78`).
3. Store reads `active`, validates its opaque generation ID, opens `generations/<id>/library.db` using schema v7, WAL and foreign keys, loads origin/profile/settings, requeues indexing and performs cleanup (`library_store.dart:136–190`).
4. `ColdLaunch` decides onboarding/library presentation. Shell initializes listeners, platform callbacks, shares/notices, reminders, widget publication and resume. It releases deferred indexing after a frame (`library_shell.dart:233–274`). This avoids awaiting extraction before UI, but cleanup still precedes the ready store.
5. Schema includes `meta`, `subjects`, `materials`, `pages`, `tokens`, `provenance`, two Classroom tables, four timetable tables. Exams are created lazily by `ExamRepository.ensureTable`. There is no separate FTS virtual table. Foreign keys protect page/token/provenance relationships; `remote_items.localDocId` is deliberately/unintentionally plain text rather than an enforced material FK.

### 2.4 Critical end-to-end paths

**File import:** Android picker/share copies content to native staging on an executor → `IncomingFile` → import UI duplicate/free-space preflight → `LibraryStore.importFile` lock → signature/size and Android decoder/PDF validation → streamed copy + SHA-256 verification + MD5 → rename staged file → transaction inserts material + metadata tokens → notification → indexer queues extraction. Native validation and Flutter import each have limits; unknown-length network downloads do not inherit the same streaming limit automatically.

**Notes:** editor controllers and span transforms → draft in `meta` → `saveNote` validates fields/document, writes material and metadata tokens in transaction, removes draft → global events. Draft ownership, revision conflicts and attachment hashes need cross-feature tests; JSON formatting is constrained but exposed as mutable maps.

**Index/search:** indexer selects queued row, owns a local job ID, reads PDF text or rasterizes sparse pages for ML Kit, inserts each page and unique token set transactionally, updates coverage and emits throttled progress. Search normalizes up to 12 unique terms, expands prefix/infix/fuzzy vocabulary, fetches token matches (5,000 per term), resolves up to 1,000 candidate materials, fetches matching pages and ranks in Dart. Results can be explicitly limited; absence from a truncated result is not proof of absence from the corpus. No measured query-plan/performance baseline exists yet.

**Delete:** six-second soft-delete/tombstone transaction → UI hides `deletedUntil != null` → undo while deadline is valid → collection at future reads/startup removes rows/files and cascades search rows. Widget projection uses a different deletion predicate (F27). Trash collection is not a durable scheduler; no assertion of immediate expiry on a completely idle process is justified.

**Relink:** reads original before import → imports replacement as separate material → reacquires lock → transfers fields/file ID to old identity, removes old content index and temporary material, deletes original file → global notification. The two phases can observe different revisions (F04); the reader's state is not reconciled immediately (F09).

**Backup restore:** inspect/decrypt archive in temporary directory → validate allowed members, checksums and records → create new generation → optionally clone manually listed local tables/files → remap/import incoming records and rebuild metadata → SQLite integrity/FK checks/checkpoint → flush/rename `active` pointer → replace store's DB/generation and close old handle → notify. Old generation retained until next foreground initialization. Publication is a useful commit boundary; worker ownership, completeness and post-publication failure handling are incomplete.

**Classroom:** page/subject controller authenticates → cached HTTP authorization client → paginated courses/attachments → parallel hydration → diff against remote memory/local MD5 → preview/save plan → confirm → bounded three-worker downloads/verified copy or duplicate linking → separate remote status update. Workmanager opens another store/service and repeats enabled/confirmed courses. There is no database-level lease across those owners.

**Timetable/reminders/widgets:** repository expands dates using term bounds, parity, breaks and overrides for app/reminder consumers → native persists a finite alarm plan. Widgets instead receive weekly rows and implement another recurrence algorithm, causing disagreement. Widget actions travel native URI → activity → Dart router; producer and consumer URI strings are inconsistent.

## 3. Prioritized findings register

Confidence: **High** = direct implementation evidence; **Medium** = invariant gap whose occurrence depends on interleaving/platform behavior. Evidence: **D** = temporary actual-code diagnostic reproduced; **S** = source/call-path confirmed; **R** = risk requiring controlled runtime reproduction. Severity does not imply a security exploit.

| ID | Severity | Confidence/evidence | Category | Finding / main evidence |
|---|---|---|---|---|
| F01 | High | High / D | Persistence | Restore omits exams and merge drops Classroom state — `backup_service.dart:80–95,251–263,518–523`. |
| F02 | High | High / D | Concurrency | Cached settings overwrite another store's writes — `library_store.dart:161–162,310–314`. |
| F03 | High | High / S, R interleaving | Persistence/jobs | Cleanup and generation publication have no cross-worker barrier — `library_store.dart:169–188`; `backup_service.dart:518–523`. |
| F04 | High | High / S | Relink/integrity | Relink reuses stale material snapshot and retains old MD5 — `library_store.dart:938–975`. |
| F05 | High | High / D algorithm | Restore | Long subject collision loop cannot make progress — `backup_service.dart:315–321`. |
| F06 | Medium | High / D + S | Security/crypto | Unbounded unauthenticated container parameters and incomplete framing validation — `backup_crypto.dart:297–347`. |
| F07 | Medium | High / S | Indexing/reliability | Page failures are swallowed into permanent text coverage states — `indexer.dart:271–320`. |
| F08 | Medium | High / S | Migration | Migration exceptions are ignored while version advances — `library_store.dart:197–219`. |
| F09 | High | High / S | Reader/recovery | Relink does not reconcile availability/error state — `reader_page.dart:419–435,685–695`. |
| F10 | Medium | High / S | Lifecycle | Image paging leaves listener bound to old item — `reader_page.dart:372,446,1097–1101`. |
| F11 | Medium | High / S | Search/pagination | Favorites title filter searches only fetched page — `library_shell.dart:2171–2184,2509–2516,2686–2697`. |
| F12 | Medium | High / S | Concurrency/UI | Import guard starts after awaited preflight — `import_page.dart:106–157`. |
| F13 | Medium | High / D | Notes/integrity | Partial deletion loses retained text formatting — `note_editor.dart:34–47`. |
| F14 | Medium | High / S | Reader/concurrency | Older find result can overwrite newer query — `reader_page.dart:583–604`. |
| F15 | High | High / S | Sync/auth | Cached token client cannot renew; reconnect has no direct recovery — `classroom_controller.dart:58–88`; adapter/package evidence below. |
| F16 | High | High / S | Sync/errors | Hydration errors become unsupported/success — `sync_service.dart:61–83,211–214`; `sync_engine.dart:51–54`. |
| F17 | High | High / S | Sync/lifecycle | Shutdown closes producers before active operations settle — `classroom_controller.dart:185–239`; `sync_service.dart:330–331`. |
| F18 | Medium | High / S | Background/errors | Background swallows failures and clears reconnect state — `classroom_scheduler.dart:19–25,55–65`. |
| F19 | Medium | High / S | Course inventory | Membership is append/update only, not reconciled — `sync_repository.dart:39–64`. |
| F20 | Medium | Medium / R | Sync/concurrency | Independent jobs lack shared lease/idempotent linking — `sync_service.dart:231–248`; scheduler/controller ownership. |
| F21 | High | High / S | Sync semantics | Existing remote revisions are ignored while reported up to date — `sync_engine.dart:48–50`. Intentional v1 policy needs explicit decision. |
| F22 | Medium | High / S | Sync/mapping | Remapping does not reconcile prior linked material — `sync_repository.dart:84–88`; `sync_engine.dart:48–50`. |
| F23 | Medium | High / S | Resources | Auth wrapper does not own underlying HTTP client — installed exact package sources; controller replacement. |
| F24 | High | High / S | Timetable | Epoch-date override rejected as weekday — `timetable_repository.dart:360–373`; `timetable_pages.dart:344`. |
| F25 | High | High / S | Reliability/alarms | Reminder plan expires without app reopening — `timetable_repository.dart:171–203`; `ClassReminder.kt:27–49,116–121`. |
| F26 | High | High / S | Widget consistency | Native recurrence omits actual timetable constraints — `widget_snapshot_builder.dart:78–105,161–167`. |
| F27 | Medium | High / S | Widget projections | Deleted/recent and favorites semantics are wrong — `widget_snapshot_builder.dart:170–178`. |
| F28 | Medium | High / S | Navigation | Widget quick actions use nonexistent routes; first exam creation unreachable ordinarily — native renderers vs `deep_link_router.dart:137–155`. |
| F29 | Medium | High / S | Timetable transactions | Multi-day save partially commits and outlives modal — `timetable_pages.dart:986–1012,1043–1055,1123–1125`. |
| F30 | Medium | High / S | Exams/UI | Reentrant save, missing error state and date-picker bounds — `exam_sheet.dart:87–106,203–210,259`. |
| F31 | Medium | High / S | Time state | Timetable strip/native labels and update boundaries become stale — `timetable_pages.dart:396–444`; `WidgetLogic.kt:141–156,203–214`. |
| F32 | Medium | High / S | Input correctness | Visible minute wheel differs from stored minute — `timetable_time_picker.dart:39–48,66–86`. |
| F33 | Low | High / S | CSV validation | Invalid 12-hour times accepted — `timetable_csv.dart:134–146`. |
| F34 | Medium | Medium / R | Widget concurrency | Overlapping snapshot writes can publish stale data/suppress retry — `widget_sync.dart:42–53`. |
| F35 | Medium | High / S | Architecture/testing | Mutable shared store, bypasses and broad invalidation lack enforceable contracts — `library_store.dart:75–122`; UI callers. |
| F36 | Medium | High / S | Delivery | Production-shaped release silently uses debug signing; no tracked CI — `android/app/build.gradle.kts:59–62`. |
| F37 | Low | High / S | Feedback/docs | Fabricated packaging progress and stale onboarding documentation — `backup_pages.dart:76–85,335–337`; `README.md`. |
| F38 | Medium | High / S | Navigation/query | File deep links only search the newest 60 materials — `deep_link_router.dart:87–96`; `library_store.dart:415`. |

## 4. Detailed remediation specifications

All paths below are relative to `D:\APP`. File/line references describe the audited baseline. Tests listed here are requirements for a subsequent implementation session, **not tests added or claimed passing in this audit**.

### F01 — Restore loses feature data

**Evidence and consequence:** `backup_service.dart:80–95` exports subjects/materials/provenance/timetable but no exams. `251–263` clones a fixed table list on merge, excluding exams, `classroom_courses` and `remote_items`. Exams are lazy DDL (`exam_repository.dart:9–25`), not recreated with data in the staged generation. Publishing it makes previously present data disappear even when the user chose merge. The external actual-service diagnostic inserted an exam and course, performed merge restore, then verified no exam table and no course row remained. `meta` is cloned, so connected/account flags can survive without corresponding course/tombstone memory. This affects exams, sync, widgets and future reimports; it is not merely an export omission.

**Design/change:** Establish an explicit persistence inventory used by schema creation, backup and generation cloning. Classify each table/key as portable user data, device/account-bound state, or reproducible projection. Move exam schema ownership into versioned migration. Merge must retain every existing local user/device table unless an explicit operation removes it. Export/import exam fields with subject-ID remapping and stable provenance. Preserve local Classroom courses, links and tombstones on merge. For replace, explicitly reset local Google linkage/reconnect state rather than pairing imported identity with stale native authorization. Do not copy credentials into portable archives.

**Compatibility/transactions:** Introduce a backward-compatible archive version or optional exam section; older archives lacking exams remain valid. Missing feature fields must not silently delete current data in merge mode. All staged rows, FK mapping and integrity checks must succeed before pointer publication. Keep old generation recoverable and test interruption before/after publish. Do not promise UI rollback after publication if durable commit already succeeded.

**Required tests:** Existing exams/courses/tombstones survive empty and nonempty merge; export→replace restores all exam fields; repeated import is idempotent; foreign-origin subject IDs map correctly; old archive supported; injected Nth-copy/write/validation failure preserves old pointer and data; replace account policy is explicit and widgets rebuild from the new generation.

### F02 — Settings lost updates across store instances

**Evidence/root cause:** `initialize` snapshots `settings` (`library_store.dart:162`); `setSetting` merges into that cached map then rewrites one JSON value (`310–314`). Background opens its own store (`classroom_scheduler.dart:19`) and writes reconnect flags (`49,65`). An instance `Lock` cannot protect another instance's stale snapshot. The temporary two-store diagnostic wrote foreground `theme=dark`, then background-style `classroomNeedsReconnect=false`; persisted settings no longer contained theme. Disconnect can similarly be overwritten by an older connected map.

**Design/change:** Introduce `SettingsRepository` with per-key persistence, or transactional read-current/merge/write for the existing JSON representation. The latter is a smaller compatibility bridge; per-key values provide cleaner ownership. Update the in-memory cache only after successful commit and reconcile foreign writes on resume/version change. Apply the same review to profile/whole-map meta writes. Expose typed settings APIs and injectable storage, not arbitrary cached mutation.

**Atomicity/compatibility:** Migrate existing JSON without dropping unknown forward-compatible keys. Store a monotonic settings revision/change stamp. Connection flags and account identity changes need one transaction. A failed write must not make cache appear committed (`setSetting` currently changes cache before I/O).

**Tests:** Deterministic two-store interleavings for unrelated keys, same key last writer semantics, background vs disconnect, DB failure/cache rollback, resume refresh, old JSON migration and unknown keys.

### F03 — Generation and cleanup ownership do not span workers

**Evidence:** Foreground startup deletes every other generation and all `temporary` content (`library_store.dart:169–188`). Background skips cleanup, but downloads into the same `root/temporary/classroom` (`sync_service.dart:255–263`). Restore clones/publishes while holding only the current store's lock (`backup_service.dart:217,251–284,518–523`). Another store/engine may still read/write the prior generation or have a download in progress. WAL coordinates SQLite writes to a database, not application generation switches or filesystem cleanup. SQLite's documented model explicitly permits concurrent connections; it does not replace a job lease ([WAL documentation](https://www.sqlite.org/wal.html)).

**Failure scenario:** Worker starts against generation A; foreground restores B; worker commits new material into A after clone/publication; next launch deletes A. Alternatively foreground startup removes a currently downloading `.part`/ready file, or treats a newly renamed background import as unreferenced before its metadata commits. The uncoordinated operations are source-confirmed; exact device interleaving and plugin multi-engine handle behavior require reproduction.

**Design/change:** Create an application storage coordinator with durable generation epoch, cross-engine/process lease and active job registry. Every mutation validates the active epoch at commit. Restore requests quiescence, cancels/joins workers, obtains exclusive publication ownership, stages a consistent snapshot, publishes, and causes consumers to reopen. Use job-scoped temporary directories and age/lease-aware cleanup. Never delete an active generation merely because one store has an older/different pointer. Coordinate opening/closing handles by engine ownership; do not infer ownership from a comment claiming a process-wide singleton.

**Tests/rollback:** Held background import at copy/rename/metadata boundaries during startup and restore; two DB connections/engines; killed process at publication; stale epoch commits rejected; active temp preserved and abandoned temp reclaimed; post-publication cache/error handling leaves usable committed DB. Retain last valid generation until verified startup/retention policy, with an explicit recovery path rather than automatic blind deletion.

### F04 — Relink has stale entity and checksum semantics

**Evidence:** `library_store.dart:938` reads `original` before calling `importFile`, which holds/releases its own lock; `950–975` later applies `...original.data`. Edits between those phases can be overwritten. Replacement copies SHA-256/size/file ID but not `md5` (`956–966`), leaving the prior file's Drive-dedupe checksum attached to new bytes. A later remote MD5 match can therefore select incorrect content. No revised `modified` timestamp is supplied either.

**Design/change:** Replace the two-material transfer with a staged binary replacement command. Capture expected file/revision, validate/copy/hash outside or inside appropriately bounded ownership, then under lock/transaction reread current row and merge replacement fields into **current** metadata. Set SHA-256, MD5, size, filename, modified/revision and extraction state consistently; delete old page/token content and emit material change only after commit. If identity/revision changed, resolve or reject explicitly. Do not silently resurrect deleted material or revert favorite/title/subject changes. Keep the old bytes until metadata is durably committed.

**Compatibility/tests:** Preserve material ID, favorite/bookmark policy and annotations intentionally; document whether page resets. Test changed-byte relink with MD5 verification; favorite/title/move while staging; delete during staging; rollback on DB failure; old-file cleanup failure; one targeted notification; no temporary visible duplicate; affected sync dedupe chooses actual new bytes.

### F05 — Subject collision resolution can loop indefinitely

**Evidence:** `backup_service.dart:315–321` repeatedly computes `limited('$original ($suffix)',60)`. A sufficiently long original loses the suffix during truncation; incrementing suffix produces the same candidate. The temporary Dart diagnostic used a 60-character subject: after the truncated candidate already existed, ten successive iterations still collided. There is no bound, and this runs inside restore's DB transaction and store lock. A valid archive with repeated long subject names from different origins/merges can hang restoration and block other mutations.

**Design/change:** Reserve grapheme budget for the suffix before truncating the base; use the actual subject limit consistently (current save permits 120). Include normalized semester in collision identity, require progress, and cap attempts with typed failure. Prefer a helper that accepts a set of occupied normalized names and returns a guaranteed fresh bounded candidate. Avoid delimiter-concatenation identity ambiguities by using a record/tuple key.

**Tests:** 59/60/120-character names, emoji graphemes, existing numbered names, repeated foreign backup merges, collisions across normalized diacritics and semesters, bounded termination. A failing rename must leave the original generation active.

### F06 — Encrypted-container parser lacks resource and framing bounds

**Evidence:** `backup_crypto.dart:297–307` reads attacker-controlled iterations/size/chunks and starts PBKDF2 before validating their consistency or the encrypted file size. `BackupService.inspect:190–194` decrypts before the ZIP size gate. Huge KDF rounds can consume resources without authenticating any data. No EOF check follows decryption, so trailing bytes are accepted. A constructed zero-size/zero-chunk container with no MAC is accepted by `decryptBackup`; the external diagnostic reproduced this. Archive inspection subsequently rejects the empty ZIP, so this is **not** a demonstrated forged valid library or AES-GCM break. The implementation uses fresh secure salt/nonces and chunk AAD; those positive properties should be retained.

**Design/change:** One strict shared header parser must validate field types, supported cipher/KDF/version, bounded positive iterations, bounded archive/plain sizes, exact `chunks=ceil(size/chunkSize)`, safe chunk index range, header semantics and expected total encrypted length before KDF/output. Version one can require its fixed iteration count or a narrow supported range. Reject impossible/zero archives and trailing data. Authenticate framing/header consistently and use a staged output removed on every failure. Add cancellation/progress with bounded work; benchmark KDF on target devices before changing its cost. A higher iteration count alone does not fix unbounded input.

**Tests:** Negative/zero/huge/fractional parameters, missing/wrong types, truncated prefix/header/chunk/tag, reordered/duplicated chunks, extra bytes, unsupported KDF, zero chunks, maximum legal archive, wrong passphrase, cleanup and cancellation. Preserve existing v1 backups that meet validated format; introduce a version only if authentication/framing changes require it.

### F07 — Indexing conflates blank pages with extraction failures

**Evidence:** `indexer.dart:271–303` catches every text/render/OCR exception, then writes text (possibly empty) as a processed page. `307–320` derives complete/partial/unreadable solely from nonempty text count. Temporary OCR/native/filesystem failure is indistinguishable from a genuinely blank page; `requeueFailed` only retries state `failed`. Resuming skips any nonempty page (`264–269`), including short embedded text whose OCR failed. No durable extraction failure cause is retained.

**Design/change:** Introduce page extraction result `{text, source, status, errorCode, retryable, attempt}` and a content revision/index version. Keep usable embedded text while marking failed OCR separately. Aggregate material coverage from page outcomes, with explicit retry for failed pages and harmless successful blanks. Inject `PdfExtractor`/`OcrEngine` and clock/cancellation boundaries. Keep per-page write atomic with tokens/progress. Native close/dispose must be in ownership-safe `finally` blocks, including failures during image creation/encoding. Index job top-level DB errors need an observable terminal result rather than an unhandled fire-and-forget `_run` future.

**Tests:** One transient OCR failure amid valid pages, blank PDF, short text with OCR failure, retry only failed extraction, pause/resume, locked PDF opened with password, malformed/zero/large pages, delete/relink during extraction, engine disposal and temp cleanup. Latin-only OCR is an existing capability limit: expose/document unsupported scripts and test Unicode search independently. Actual OCR/engine quality and memory pressure require Android fixtures.

### F08 — Migrations suppress unexpected failure

**Evidence:** v7/v6 column additions catch all errors (`library_store.dart:197–219`) rather than only a verified preexisting-column case. SQLite can commit a new user version after callbacks swallow genuine migration failure, leaving code expecting absent columns. No historical-schema migration matrix was found. The current conditional order is not itself a proven broken migration: creating older missing Classroom tables later includes current columns.

**Design/change:** Implement deterministic version-step migrations using schema inspection only for deliberately supported legacy variants. Unexpected error must roll back upgrade and keep original DB recoverable. Centralize all tables, including exams, in schema lifecycle. Specify application invariants for state enums, boolean/range fields, local links and active term; add constraints/indexes through evidence-based migrations rather than ad hoc creation. Validate affected data before adding constraints.

**Tests:** Fixtures at each supported v1–v7 schema, fresh-vs-upgraded schema equivalence, missing/duplicate legacy column variants, forced SQL failure rolls back version/data, FK checks, open/reopen and rollback after interrupted upgrade. Capture actual Android SQLite version/compile options and `EXPLAIN QUERY PLAN` for hot queries before choosing new indexes.

### F09 — Reader does not recover coherently after relink

**Evidence:** Reader subscribes to per-item changes (`reader_page.dart:372`), whereas store relink ends with `changed()` only (`library_store.dart:979`). Its action then calls `check()` against the old in-memory item (`reader_page.dart:685–695`). `refresh:432–435` replaces the item but does not recompute missing/error/readiness. With indexer paused or backlogged, missing-file recovery can keep checking the deleted old file; later indexer events may update identity but leave `missing=true`. Corrupt PDF failure also needs explicit reset.

**Specification:** Relink command returns committed `MaterialItem` and emits targeted postcommit change. One reader replacement method updates item, availability and document epoch, clears applicable failure/password-cancellation/readiness/search state, and recreates file-dependent controller/reference. Avoid resetting unrelated reading preferences. Check availability again on resume if external deletion is possible. Handle deleted current material explicitly rather than ignoring `next == null` forever.

**Tests:** Missing PDF/image with paused indexer, corrupt replacement, password-protected PDF, failed relink leaves original state, delayed old callbacks after replacement, immediate display of replacement, deletion while open. Existing store-level relink test `core_test.dart:203–255` does not exercise reader recovery.

### F10 — Reader item subscriptions leak after image paging

**Evidence:** Listener attaches to initial item at `reader_page.dart:372`; image paging mutates `item` (`1097–1101`); dispose removes listener using the new ID (`446`). The original notifier retains the reader callback, while updates to current image are missed.

**Specification:** Keep an explicit bound ID; centralize identity changes in `bindMaterial(next)` that detaches the prior ID, attaches new ID and updates opened/resume/continue/availability consistently. Dispose the actually bound subscription. Consider a disposable subscription abstraction instead of paired string-dependent calls. Store should release unused item notifiers through defined ownership, not retain one indefinitely for every observed/deleted ID.

**Tests:** A→B→A paging; mutate A while B is active; rename/delete/relink B; repeated route open/page/close; verify listener counts and resume metadata. This does not require a new state-management framework.

### F11 — Favorites search is truncated before filtering

**Evidence:** `LibraryStore.materials` defaults to 60 rows; shell fetches a limited page (`library_shell.dart:2171–2184`), filters favorites titles locally (`2509–2516`), then gates more-results action on filtered length (`2686–2697`). A unique match only on favorite 61 reports empty and offers no path to it.

**Specification:** Repository query accepts the actual title filter and applies normalized matching before pagination. Return `{items, hasMore, nextCursor}` using deterministic sort/tie-breaker; reset paging on query/type/sort changes. Decide title-only vs full search deliberately; current feature need not be silently expanded to OCR content. Use consistent Unicode/case semantics rather than `LIKE` assumptions.

**Tests:** 61/120+ favorites, match only past first page, sparse matches across pages, no matches, clear query, diacritics/emoji, type and sort changes, deletions while paginating. Validate query plan on realistic corpus.

### F12 — Import submission guard is acquired too late

**Evidence:** `import_page.dart:106–157` awaits free-space check before setting busy and has no initial reentry guard. Multiple callbacks can snapshot the same entries and run overlapping loops. Keeping duplicates permits extra rows; ordinary dedupe can still corrupt outcome counters/status. Back during preflight can dispose state before unguarded updates/controller reads.

**Specification:** Synchronously acquire one submission owner before the first await. Snapshot/validate immutable selected entries and field values. Model preflight/import/cancel/completed/error, use one `try/finally`, and check mounted plus operation epoch after awaits. Make cancellation retain sources until consumers finish. Use idempotent operation/entry IDs for retry where commits can occur before UI acknowledgment.

**Tests:** Delayed platform free-space future + double tap, keep-duplicates mode, back during preflight, failed validation/space check, cancellation between files, source disappearance and partial batch failure. Counters must reflect committed rows exactly once.

### F13 — Text span transform loses surviving formatting

**Evidence:** For `abcdef` with bold `[2,5)` (`cde`), deleting prefix `abc` leaves `def`; retained `de` should be bold `[0,2)`. `note_editor.dart:39–43` leaves start at 2 and shifts end to 2, then drops span. The external diagnostic using the actual `NoteTextController` reproduced empty spans.

**Specification:** Extract a pure interval edit transform with explicit insertion affinity and overlap rules. Positions before edit stay; positions after deleted interval shift by delta; positions inside replacement map to the correct edit edge. Operate in Flutter's UTF-16 text offsets, validate bounds and preserve span kind. Account for replacement, paste, composing text and undo behavior. Do not change persisted offset units without a format migration.

**Tests:** Partial left/right overlap, internal/full-span deletion, replacement through span, edge insertions, multi-span intersections, surrogate pairs/graphemes, IME and undo/redo. Existing `visual_test.dart:434–451` only covers simpler transformations.

### F14 — Reader find accepts stale results

**Evidence:** `reader_page.dart:583–604` captures terms, awaits page query, then installs results if mounted; there is no request/material epoch. An earlier slow query can replace a later result or restore matches after clear. Unlike this code, `SearchPage.run:181–228` already guards with an epoch.

**Specification:** Use query/document epoch and immutable request snapshot; invalidate on clear, material replacement and dispose. Install only when mounted, identity and epoch match. Coordinate native pdfrx find and indexed fallback with one displayed query. Normalize each candidate page once, avoid unbounded full-page payloads where possible.

**Tests:** Reverse completion order, clear during pending request, relink/page identity change, dispose, indexed and embedded-text search agree. Loading and normalizing all page text is source-confirmed work; jank severity needs a measured large-PDF profile.

### F15 — Token renewal and reconnect are incomplete

**Evidence:** `google_classroom_clients.dart:54,66` calls the installed authorization extension. Controller caches `_service` (`classroom_controller.dart:72`). Exact installed extension `extension_google_sign_in_as_googleapis_auth-3.0.0/lib/extension_google_sign_in_as_googleapis_auth.dart` creates credentials with expiry `now + 365 days`, null refresh token and a nonrefreshing `authenticatedClient`. This synthetic expiry is not actual access-token validity. Installed `googleapis_auth-2.3.4/lib/src/auth_functions.dart:39–45` documents no automatic refresh. Connected page shows course list rather than connect action (`classroom_sync_page.dart:154`); needs-reconnect status (`613–615`) offers text but retry still uses cached client.

**Specification:** Owned authorization provider acquires fresh native authorization at the appropriate request/session boundary, invalidates/reacquires once on typed auth failure, and exposes a direct interactive reconnect action. Never pretend a refresh token exists. Replace and close old service/client before installing another. Persist reconnect consistently; clear only after verified authenticated operation. Handle user cancellation without setting successful connection state. Keep scopes in a single reviewed contract.

**Tests:** Token expiry with page left open, revocation, silent reauthorization succeeds/fails, interactive reconnect cancellation/success, repeated 401 stops without loop, app/background transitions. Real Google Cloud account/consent configuration remains an external test requirement.

### F16 — Hydration failure is fabricated into unsupported/success

**Evidence:** `sync_service.dart:61–83` catches all hydration errors, including auth/network/cancellation, and synthesizes a nondownloadable attachment. MIME may remain unknown `application/octet-stream`; diff checks unsupported before download permission (`sync_engine.dart:51–54`). Final failure count only includes later download/link failures (`sync_service.dart:211–214`). Thus a complete metadata outage can be labeled up to date.

**Specification:** Return typed hydration outcomes or propagate auth/cancellation. Distinguish actual unsupported MIME, missing, forbidden, transient network/service failure and unknown. Retain last-known metadata on transient failure. Include unresolved metadata failures in durable run/course results. Never infer a permission or file diagnosis from generic exceptions.

**Tests:** All hydration requests return 401/503/socket errors; one failure among valid files; cancellation during retry; actual unsupported MIME; `canDownload=false`; missing item; final status and retry affordance accurately reflect unresolved work.

### F17 — Sync shutdown races active producers

**Evidence:** Controller dispose/cancel closes service/subscription/client without joining `_guard` (`classroom_controller.dart:185–239`). Awaited action later notifies listeners; service emits to `_progress` after awaited work (`sync_service.dart:186,222`) even after `close:330–331`. Disconnect options remain reachable while busy (`classroom_sync_page.dart:139–145`), and sheet auth completion can update dismissed state (`26–27,105–106`). Tombstone/course deletion can race late importer/status writes.

**Specification:** Operation owner holds cancellation token, generation/account epoch and active task Future. Shutdown order: prohibit new work → signal cancellation → await producers/I/O/import boundary → close streams/clients → clear links → notify live consumers. Dispose must suppress future state emission; asynchronous resource cleanup should have an owned completion path. A canceled operation must not be reclassified as unsupported or success.

**Tests:** Held completers during enumeration/hydration/download/import followed by back/dispose/disconnect; no post-close events, disposed notifications or resurrected links. Reconnect while old task drains; cancel idempotence; cleanup/error path exactly once.

### F18 — Background result handling erases failures

**Evidence:** Scheduler catches every per-course error without recording it (`classroom_scheduler.dart:55–63`), then clears reconnect (`65`). Enumeration may fail before service stores course state. Dispatcher catches everything and always returns success (`19–25`), defeating meaningful transient retry despite configured backoff.

**Specification:** Share foreground/background typed run result. Auth failure sets reconnect and stops unauthorized work; transient failure records safe diagnostics and requests bounded scheduler retry; permanent per-item failure stays actionable without hot loops. Inject session interface/service factory. Do not close another engine's DB on an assumption about shared instance semantics; define ownership explicitly with F03.

**Tests:** Successful multi-course worker, 401, network outage, unknown DB error, mixed course outcomes, retry exhaustion, disconnected worker no-op and reconnect flag preserved. Existing scheduler tests cover only no-auth/throwing-auth/unconnected paths.

### F19 — Course inventory never converges to membership

**Evidence:** `sync_repository.dart:39–64` only inserts/updates returned rows. `syncAll` and scheduler iterate stored courses (`classroom_controller.dart:161–170`; scheduler `55–60`) without refreshing membership. Populated course UI has no distinct refresh-courses operation. New enrollment may never appear and removed membership remains enabled.

**Specification:** Separate membership refresh from file sync. Reconcile only after complete successful paginated enumeration, mark removed/inaccessible/archive transitions explicitly, preserve downloaded material. Provide discoverable refresh and retain old snapshot after partial API failure. Namespace course state by authenticated account; global connected boolean is not provenance.

**Tests:** New/removed course, active→archived, changed teacher metadata, empty complete result, failed second page, account switch, historical downloads kept and inaccessible courses no longer retry indefinitely.

### F20 — Missing shared job/idempotency invariant

**Evidence/risk:** Each page/subject/background service owns its own guard; `LibraryStore.lock` serializes individual commands, not the entire sync job. `_linkDuplicate` (`sync_service.dart:235–243`) may copy the same source into target subject in two concurrent runs. Reset memory bypasses operation guard (`classroom_controller.dart:176–180`), and import/link commits are separate. Occurrence frequency was not measured; controlled interleaving is required before claiming duplicate counts.

**Specification:** Durable lease keyed by account/course with epoch and expiry; idempotent `ensureMaterialInSubject` and atomic remote linking invariant. Reset/remap/disconnect invalidates running epoch and waits for safe commit boundary. Design crash reconciliation between file import and remote status update; identify/reuse committed imports rather than copying again. Preserve permanent user-delete tombstones.

**Tests:** Two previews then concurrent duplicate links, crash after local import before remote link, reset during hydration, mapping/disconnect while worker imports, lease owner crash and expiry. SQLite uniqueness should enforce the chosen identity where feasible, with an explicit local deletion/link FK policy.

### F21 — Remote edits are intentionally ignored but status promises freshness

**Evidence/qualification:** `sync_engine.dart:48–50` treats any done/non-null local ID as known without comparing checksum/modified time. Stored MD5 exists (`sync_repository.dart:137`); modified time is persisted but not represented in stored diff model (`291`). PROJECT_STATE.md:110 explicitly calls this “v1 edit-ignore.” Therefore **the limitation is confirmed; it is not evidence the implementation accidentally violated a documented version-update policy**. User impact remains high when a teacher updates the lecture PDF and the app reports up to date.

**Decision/specification:** Choose either honest import-only semantics (“new attachments imported; prior downloads are snapshots”), with remote-change detection/notice, or revision-aware synchronization. Recommended safe revision design keeps last imported remote checksum/version/modified time, detects changed binary/Google-native export, stages new bytes and preserves user annotations/old valid version until committed. Do not silently overwrite annotated documents. Resolve product policy before changing existing files.

**Tests:** Unchanged version, same Drive ID/new checksum, Google Doc changed without MD5, local annotations, tombstone precedence, interrupted update, remote change with no permission, snapshot-mode accurate status. This finding is a product/architecture work package, not authorization to replace files during this audit.

### F22 — Course remapping leaves existing linked material elsewhere

**Evidence:** `sync_repository.dart:84–88` changes subject mapping only. Existing done item is still skipped by diff. Course mapped A→B can claim saves to B while prior files remain solely in A.

**Specification/decision:** Define whether mapping is future-only, copy-prior or move-prior. Disclose future-only if retained. For reconciliation, plan transfer against target subject under mapping revision, deduplicate idempotently, preserve local files/tombstones and shared-course links; never delete another course's material without an explicit ownership policy.

**Tests:** A→B→A, source already deleted, destination already has bytes, shared attachment across courses, interrupted transfer, concurrent sync, repeat mapping. Persist mapping and reconciliation result so retry is safe.

### F23 — HTTP client ownership is leaked

**Evidence:** Installed authorization extension constructs `http.Client()` and wraps it without `closeUnderlyingClient`. Installed `googleapis_auth-2.3.4/lib/src/auth_functions.dart:55–67` defaults that flag false. App's `_client.close()` therefore does not own/close the underlying client allocated inside the extension. Reconnect replacement (`classroom_controller.dart:58–59,84–88`) can overwrite prior resources too.

**Specification:** Authorization provider explicitly owns underlying transport, authentication wrapper and cancellation lifecycle. Construct owned client with close propagation; avoid hiding unowned allocation inside convenience extension. Close on success replacement, auth failure and shutdown, after producers stop (F17). Do not add a second client owner that closes active shared requests.

**Tests:** Instrument transport close count through connect/failure/reconnect/disconnect/dispose; repeated cycles allocate/release equal counts; delayed request shutdown. Socket/memory growth on device remains unmeasured.

### F24 — Timetable date/weekday contract prevents cancellation

**Evidence:** UI passes an epoch day for “Cancel just today” (`timetable_pages.dart:344`; `timetable_models.dart:13–31`); repository rejects values outside 1..7 (`timetable_repository.dart:371–373`). Occurrence matching uses actual epoch days (`timetable_occurrences.dart:23–26,45`). Existing test uses `day:5` (`test/timetable_test.dart:407–415`), which satisfies wrong validator but is not a modern date.

**Specification:** Rename API field to `epochDay` and distinguish weekday explicitly, preferably through small value types or named constructors. Validate supported date range/actual occurrence and action-specific times, not weekday range. Keep persisted epoch-day representation; fix archive override validation too (`backup_service.dart:879–887` repeats the wrong constraint). Surface menu errors without unhandled futures.

**Tests:** Through real UI cancel a class on a 2026 date, assert occurrence and reminder omitted for that date only; undo; next week unaffected; move override/time/room; backup roundtrip with real epoch-day override; invalid/missing class errors.

### F25 — Reminders stop after the finite horizon

**Evidence:** `timetable_repository.dart:171–203` emits only 14 days and caps at 60 alarm entries. `ClassReminder.kt:27–49` handles firing but does not replenish; boot/time-change restoration (`116–121`) re-arms saved finite list. Shell regenerates on launch/resume/data events (`library_shell.dart:241–245,371–375,411–414`). Without reopening, later classes have no scheduled alarms; dense schedules exhaust cap sooner.

**Specification:** Durable replenishment before earliest plan exhaustion, with background owner and explicit expiry/cursor. Persist enough recurrence/domain input or schedule a refresh worker that can independently load current timetable. Rebuild after reboot, timezone/time change, update and permission change. Replace alarm plan atomically; tag revision so older refresh cannot reintroduce deleted classes. Expose actual permission/scheduling state. Retain inexact fallback when exact grant absent and avoid promising exact delivery under OS restrictions.

**Tests:** Simulated >14 days and >60 entries with app closed, reboot near horizon, daylight/timezone changes, revoked/regranted permission, class deletion during refresh, failed refresh/retry, duplicate alarms absent. Verify on physical Android/OEM constraints as well as emulator; no emulator profile proves background delivery universally.

### F26 — Widget recurrence contradicts the timetable

**Evidence:** `widget_snapshot_builder.dart:78–89` exports weekly day/start/end but omits term bounds, breaks and parity; builder never loads breaks (`161–167`). Exception cancellation checks `o.action == 'cancelled'` (`104`) while repository stores `cancel`. Native `WidgetLogic.kt:77–88,125–156` repeats weekdays, and exception matching lacks full occurrence identity/move semantics. Holidays, odd/even weeks, term boundaries and moved classes can be displayed incorrectly.

**Specification:** Use existing Dart occurrence calculator to produce a versioned **dated occurrence** widget projection with occurrence/class IDs, local date, start/end, room, timezone context and valid-through timestamp. Kotlin formats display states and chooses among supplied dates; do not maintain a second recurrence engine. Define replenishment/expired snapshot behavior and cap by date/coverage, not arbitrary first 60 raw classes. Retain v1 parsing fallback while installed widgets upgrade.

**Tests:** Shared Dart→JSON→Kotlin fixtures for term start/end, holiday, odd/even, cancel/move, equal start times/different IDs, DST/timezone, large schedules and snapshot expiry. Pure Kotlin unit tests alone do not validate Dart producer semantics.

### F27 — Widget recent/favorite queries use wrong domain predicates

**Evidence:** `widget_snapshot_builder.dart:172` filters `state != 'deleted'`; actual soft deletion uses `deletedUntil` (`library_store.dart:1005–1013,1043–1060`) and leaves extraction state unchanged. `favoriteSubjects=subjects.take(4)` (`178`) ignores favorites entirely; favorites are material flags, not subject schema fields. Recent payload also overloads file/material identity (`116`) and needs explicit type for reliable routing.

**Specification:** Repository-owned projection selects only `deletedUntil IS NULL`, handles file availability/type explicitly, and uses correct canonical material IDs. Decide whether Favorites widget means starred materials or subjects containing starred materials; either must derive from actual favorite state and order/count correctly. Preserve current deep-link compatibility for older file IDs where necessary.

**Tests:** Real SQLite projection with opened/deleted/undone/purged material, missing file, note recent item, zero favorites despite subjects, favorite only beyond first four subjects, favorite removal/reordering. Existing DTO-only snapshot tests do not execute the faulty SQL.

### F28 — Native action routes and exam creation are disconnected

**Evidence:** `SearchQuickAddRenderer.kt:22–23,90–91` emits `/notes/new` and `/files/add`; Dart recognizes `/note/new` and `/import` (`deep_link_router.dart:137–155`), otherwise Library. `ExamCountdownRenderer.kt:153–156` sends empty add-date action to `/timetable`; only `DeepLinkRouter` invokes `showExamSheet` in runtime Dart. A new user has no ordinary in-app entry to create the first exam.

**Specification:** Publish one typed URI contract with canonical builders/parse tests shared through fixtures across languages. Correct native actions, retain old aliases for installed widgets, validate IDs and route stale/deleted IDs to an actionable fallback. Expose deliberate exam creation entry in app and `/exam/new` from empty widget. Keep repeated intents/back stack deterministic; do not auto-create records merely by opening a URI.

**Tests:** Every URI emitted by native renderers resolves to expected Dart route, cold/warm launch, repeated identical intents, malformed/untrusted query values, onboarding/pending shares, missing material and system back. Device observations are qualified by installed APK identity in section 8.

### F29 — Multi-day class creation is not atomic

**Evidence:** Editor loops over selected days and calls independent `saveClass` transactions (`timetable_pages.dart:986–998,1043–1055`; repository `300–347`). Failure after first commit leaves subset; retry can duplicate. Modal completion disposes controllers (`1123–1125`) while async callbacks can still read fields/clear controllers/call sheet setter (`1003–1012,1046–1048`).

**Specification:** Immutable draft captured before awaiting; repository `saveClassBatch(draft, weekdays, expectedRevision/operationId)` validates every row, writes all selected days in one transaction/lock and emits one change event. Dedicated stateful modal owns busy/error/mounted/cancel lifecycle. Define editing an existing multi-day group rather than inventing group ownership if none exists. A failed batch must not leave a silently partial success.

**Tests:** Inject Nth insert failure → zero new rows; retry → exactly one per day; rapid tap; dismiss during delayed save; input changes while pending; conflict validation across selected days; one notification after successful commit.

### F30 — Exam editor lacks save ownership and recovery

**Evidence:** `exam_sheet.dart:87–106` allocates new UUID on every invocation, has no saving guard/catch; save action remains enabled (`259`). Two pending saves can create different IDs and pop twice. Repository performs lazy DDL and replace insert (`exam_repository.dart:9–25,63–74`) without the store's mutation/event contract. Existing exam date can age outside picker limits now−30..now+365 (`exam_sheet.dart:203–210`) and assert on edit.

**Specification:** Allocate draft ID once; acquire saving flag before await; validate typed/bounded subject/date/time/room and FK, provide inline actionable failure, disable repeat save and pop once while mounted. Schema belongs to migrations (F01/F08); repository commands use transaction/lock and postcommit exam-specific event. Clamp picker initial date to supported bounds or expand bounds around existing valid date without changing saved data. Check mounted after picker completion.

**Tests:** Delayed double save one row/one pop, write failure retains draft, subject removed while open, stale initial dates, timezone/date-only representation, canceled picker, disposal while awaiting, deletion and widget refresh. No exam-specific tests were found in baseline.

### F31 — Clock-driven state has no consistent refresh owner

**Evidence:** `TimetableStrip` caches a future and refreshes on timetable data only (`timetable_pages.dart:396–444`), so “Now” can remain after class ends without a data event. Native `NextClassRenderer.kt:104–114` labels every DoneForToday next entry “Tomorrow” even when `WidgetLogic.kt:141–156` chooses a date more than one day away. Boundary selection omits start−60-minute active window (`203–214`); XML periodic updates at 30 minutes partially mask it, so this is not a claim it never updates.

**Specification:** Inject clock; compute next semantic boundary and schedule one timer while visible, cancel on dispose, recompute on resume/timezone/clock change. Use actual next date/weekday for labels. Schedule countdown threshold natively with best-effort freshness and expired snapshot behavior. Avoid permanent periodic UI polling when a boundary timer suffices.

**Tests:** Frozen-clock crossing start/end/midnight, Friday→Monday, hidden/resume, 61→60 minutes, empty/expired schedule, daylight saving and manual clock changes.

### F32 — Time wheel shows a different minute from its value

**Evidence:** `timetable_time_picker.dart:39–48` keeps exact `_minute` but positions five-minute wheel at rounded value; callbacks (`66–72`) can emit hidden original minute. External update repeats mismatch (`79–86`). Imported 08:32 looks like :30, but changing hour emits :32.

**Specification:** Prefer representing exact imported minutes in wheel so no-op editing preserves data and visible selection equals output. Alternatively round once under explicit product policy and update both model and visible state together. Do not silently round on unrelated rebuild. Correct hour/AM-PM transitions at midnight/noon.

**Tests:** 08:32, 23:59, :00/:55, external update, hour/meridiem change, no-op save, selection/output equality and no feedback loop.

### F33 — Invalid AM/PM input accepted by CSV parser

**Evidence:** `timetable_csv.dart:134–146` adjusts meridiem and only checks final hour <=23, so `13am` and `00pm` map to unintended times.

**Specification:** If meridiem present, require original hour 1..12 before conversion; without it allow 0..23. Keep line-level diagnostics. Document supported delimiter/quoting grammar; multiline quoted fields are not currently supported and require a decision before replacing parser.

**Tests:** 00/01/11/12/13/23 with am/pm, minute bounds, noon/midnight, whitespace/dots, ranges and invalid rows; property tests require accepted output in range and consistent roundtrip.

### F34 — Widget publication lacks serialization/version control

**Evidence/risk:** `WidgetSync._push:42–53` can overlap timer/flush calls, builds data through separate awaits, writes JSON and updates `_last` before refreshing all providers. Slow older build may publish after newer one; a provider update failure leaves `_last` set and can suppress retry. Controlled delayed HomeWidget test is still required; not asserted as observed launcher corruption.

**Specification:** Single-flight dirty-loop publisher with store generation/data revision, discard stale builds, snapshot-consistent repository projection, and per-provider delivery acknowledgment. `_last` represents successfully delivered revision, not merely attempted write. Retry failed provider updates without losing new pending data. Add unbind/dispose/reset for static store owner and generation changes; do not keep a disposed store globally.

**Tests:** Reverse build/save completion, concurrent flush/request, one provider failure then identical snapshot retry, new change during publish, restore generation switch, pause/dispose and empty snapshot. Contract DTO should include revision/validity while stable payload equality remains meaningful.

### F35 — Architectural contracts are not enforceable

**Evidence:** `LibraryStore` exposes mutable DB/generation/settings/profile and public notifier handles/factories (`75–122`); core persistence also validates native PDF/images; UI calls SQL for import/dedupe, attachments, reader find and index rebuild. Shell combines navigation, imports, reminders and data query lifecycle. `changed()` fans every general mutation into timetable replanning and subject/widget work. `DataRow` models hold mutable maps, so “immutable entities” is inaccurate. These are maintainability defects with concrete consequences in F01–F04/F09/F24/F26, not a demand to mechanically apply every SOLID acronym.

**Specification:** Introduce a narrow composition root owning storage coordinator, typed repositories, job coordinator and platform adapters. Separate subject/material/note/settings/query repositories from file staging/extraction; keep SQL transactions behind command interfaces. Emit typed postcommit events with affected IDs/revision/generation, so indexer/search/widgets/reminders subscribe only to relevant changes. UI owns presentation/controllers; services own durable workflows. Reuse pure occurrence/normalization code. Avoid adding an event bus/global DI container without clear lifetime and tests. Remove unused `ClassroomSyncStateMachine` or make real production transition ownership use it: its isolated passing test does not validate controller transitions.

**API direction:** `MaterialCommands.import/relink/delete`, `MaterialQueries.page/get`, `SettingsRepository.update`, `IndexCoordinator.retry/status`, `BackupCoordinator.restore`, `SyncCoordinator.run/cancel/join`, `OccurrenceQueries.range`. Return typed results including commit identity. Preserve behavior through adapters first; split files after transaction/event contracts stabilize. LibraryStore can remain a compatibility facade temporarily.

**Acceptance/tests:** Feature tests operate against injected repositories/extractors/clock/transport without Flutter binding unless rendering is needed. Data change emits one relevant event; page/opened update does not replan every alarm; no direct SQL in UI commands. Migration schema and backup table inventory agree. Do not make line count alone an acceptance criterion; independent testability and invariant ownership are the goal.

### F36 — Delivery gate permits development-signed production-shaped artifacts

**Evidence:** `android/app/build.gradle.kts:59–62` silently selects debug signing when release credentials absent. No tracked CI configuration was discovered. Manifest/provider/security behavior and Kotlin are outside `flutter analyze` (Android explicitly excluded). `pubspec` SDK range is broad and does not pin Flutter; local commands rely on `D:\SDK`.

**Specification:** Explicit development-release opt-in/flavor; production bundle task fails clearly without signing inputs. Pin/document supported Flutter/JDK/Gradle/Android SDK and lock dependency resolution. Add CI analyze, full Dart tests, historical migration tests, Kotlin tests, Android build/merged-manifest and signing checks, dependency advisory report and retained diagnostics. Keep secrets in approved signing storage, never in source. Verify native integration-test shim remains inert and not accidentally relied on in production.

**Acceptance:** Missing production key fails; deliberate local development build still works; `apksigner verify --print-certs` matches intended certificate; reproducible clean build and native tests pass. Build blocker observed here must be resolved at host/runtime level before claiming native gates pass. No upgrade or build configuration was changed in this session.

### F37 — Misleading progress and obsolete project documentation

**Evidence:** `backup_pages.dart:76–85` increments packaging material count every 180ms, independent of actual export progress; UI claims packaging X of N (`335–337`). `README.md` still claims no account/cloud connection and unencrypted backups, and references absent historical root documents; actual source has Google Classroom and optional encryption. Project state also has stale file/platform descriptions. Source truth and previously claimed verification diverge.

**Specification:** Use indeterminate packaging or phase callbacks tied to completed work, with separate destination-save status. Update README/setup/state around actual supported platform, current schema/backup/auth behavior and exact reproducible commands. Move historical quality claims into dated records with artifact identity. Treat diagnostic scripts as opt-in: several rely on external `D:/_ref/navpill-tools`/emulator state, manipulate settings or fixture DBs; document destructive fixture behavior and restore system settings in `finally` before reuse.

**Tests/acceptance:** Slow/failing export never fabricates completed materials; zero/many materials and canceled destination picker have correct state. All active doc links resolve; runtime inventory matches files; audited build/test claims distinguish current evidence from history. Preserve user reference assets and existing recordings; this finding does not authorize deletion.

### F38 — Deep-linked files outside the newest 60 are falsely unavailable

**Evidence:** `DeepLinkRouter.handle` resolves a file ID by calling `store.materials(verifyFiles:false)` (`deep_link_router.dart:87–96`); that query has default limit 60 and added-date ordering (`library_store.dart:415,440,443–444`). A previously opened older document can appear in the Continue widget (ordered by opened time), yet its URI fails lookup once more than 60 newer materials exist. This is separate from the malformed quick-action URI defect.

**Specification:** Repository query resolves canonical material ID directly, with an indexed legacy `fileId` lookup only for backward-compatible widget links. Enforce live/deleted predicate and availability separately, without a paginated list scan. Preserve type: note routes to appropriate editor/reader policy. Clamp/validate requested page against actual document after load. Add a fileId index only after query-plan evidence and uniqueness/ownership policy.

**Tests:** 61+ materials and oldest file's URI, recently opened old file widget, canonical material and legacy file IDs, note, soft-deleted/missing/relinked item, invalid/negative/oversized page and cold/warm start. This was discovered in the dedicated coverage pass by tracing widget projection ordering into router lookup.

## 5. Cross-cutting root causes and target invariants

1. **Persistence inventory is informal.** Schema, backup export, merge cloning, widget queries and docs each describe their own subset. Adding exams was locally successful while globally losing recoverability. Make data ownership and portable/device/derived classification executable, and test it against `sqlite_master`.
2. **Locks are mistaken for global coordination.** A per-object `Lock` protects individual foreground commands; it cannot serialize another store/engine, whole workflow or generation switch. Use transactions for atomic data changes, optimistic revisions for stale commands and durable leases/epochs for cross-owner workflows. Do not hold a UI-wide lock across arbitrary network waits.
3. **Identity is overloaded.** Material IDs, file IDs, remote IDs, weekday and epoch day, imported origin and authenticated account are passed as loosely typed strings/ints/maps. Bugs occur exactly where those values cross boundaries. Type the boundary and test the serialized contract; avoid introducing dozens of wrappers without actual ambiguity.
4. **Notifications are not a change model.** Global/subject/timetable/item/indexer channels have inconsistent meanings; reader and widgets miss relevant changes while unrelated alarms replan. Define typed postcommit events and revision-based reconciliation on resume/background completion.
5. **Async resource ownership ends at the widget.** Tasks outlive controller/route/service; cancellation flags do not join producers. An operation must own task, cancellation, resources and durable outcome, with one shutdown barrier.
6. **Unknown errors become successful-looking domain facts.** Hydration becomes unsupported, page extraction becomes blank, scheduler returns success and crypto claims every header is authenticated despite zero authenticated chunks. Preserve uncertainty and typed failure states; do not invent content/permission diagnoses.
7. **Tests validate convenient surrogate contracts.** Weekday-shaped override fixtures, DTO-only snapshots, unused state-machine tests and store-only relink tests pass while real producer/consumer journeys fail. Add tests across the actual boundary and include deterministic failure/reordering cases.
8. **Presentation craft outpaced delivery assurance.** Animation/widget systems have many tests and historical screenshots, while imports, auth, background work, exams and native contract paths have minimal coverage. Keep craft, but move verification investment toward data loss and unattended reliability.

Target invariants for implementation:

- Every committed material points to validated owned bytes (or explicit missing status), with consistent content hashes and content-index revision.
- Merge preserves existing user/device-bound state unless the user explicitly requested removal; replace has declared account and recovery semantics.
- A stale generation/account/job cannot commit after reset/disconnect/restore publication.
- Every mutation has one durable outcome and appropriate postcommit event; cache never claims an uncommitted write.
- Every native URI and snapshot field has a tested producer/consumer contract and compatibility policy.
- Every scheduled reminder plan has a known validity horizon and replenishment owner.
- Extraction failure, blank content, unsupported content, cancellation and missing permission remain distinguishable.

## 6. Ordered refactoring and migration roadmap

| Package | Findings / prerequisites | Risk and expected impact | Implementation / rollback / acceptance |
|---|---|---|---|
| WP0 — Freeze evidence and add failure fixtures | None | Low; establishes reproducible baseline | Preserve working tree, pin toolchain, retain archive/schema/device fixtures without personal data. Add regression tests for F01/F02/F05/F13/F24/F28 before fixes. Record failures against current code. No production data migrations yet. |
| WP1 — Persistence completeness and migrations | F01/F08; WP0 | High data compatibility risk; prevents restore loss | Central table/key inventory, migrate lazy exams, archive compatibility and exam provenance. Preserve local Classroom state on merge. Backup old DB, run v1–v7/current schema matrix, verify staged generation before publish. Roll back by retaining prior generation/schema-compatible binary; never downgrade DB version blindly. |
| WP2 — Storage and job coordination | F02/F03/F04/F20; WP1 ownership inventory | High concurrency risk; protects against lost updates and stale writes | Implement per-key/transactional settings, revision-checked material commands, cross-worker lease/generation epoch and safe cleanup. Add controlled multi-owner crash/interruption tests. Preserve pointer recovery and reject old epochs. Do not enable new background behaviors until handoff tests pass. |
| WP3 — Auth and sync execution | F15–F23; WP2 | High external API/lifecycle risk; honest sync/reconnect | Owned authorization/transport, typed hydration/run results, cancel-and-join, membership refresh and idempotent linking. Resolve F21 snapshot/revision policy and F22 remap policy before modifying downloaded files. Rollback retains prior local bytes and does not erase tombstones. Real-account smoke required. |
| WP4 — Reader/import/note correctness | F09–F14; F04 command boundary | Medium; immediate recovery and editing reliability | Bind item identity correctly, reconcile relink, request epochs, import submission owner, pure span transform. Keep existing persistence format when possible. Regression tests with delayed futures and paused indexer; emulator missing/corrupt/locked fixtures. No wholesale reader rewrite justified before these fixes. |
| WP5 — Date-domain and timetable commands | F24/F29/F30/F32/F33; WP1 | Medium; correct cancellations/atomic editing/exams | Separate epoch day/weekday, batch save, guarded exam editor/date bounds, exact visible minute and CSV validation. Transaction tests include failure on Nth row, real dates, archive roundtrip. Keep existing dated override representation. |
| WP6 — Unify occurrence projection and durable reminders | F25/F26/F31; WP5/WP2 | High native/background risk; actual timetable matches notifications/widgets | Reuse dated occurrence domain for versioned widget/reminder payload; replenishment worker, validity horizon and timezone/resume refresh. Maintain parser compatibility during rollout and cancel superseded alarm IDs. Device reboot/permission/timezone tests and simulated multiweek closure required. |
| WP7 — Native routes/projections/publication | F27/F28/F34/F38; WP6 contract | Medium; correct widget actions and freshness | Canonical URI builders with legacy aliases, direct material lookup, favorites/deletion semantics, serialized revisioned publication. Golden contract fixtures and real launcher smoke. Old widgets must recover without remove/re-add. |
| WP8 — Extraction/search resilience and scale | F07/F11/F14; WP2/WP4 | Medium/high memory/format risk | Injectable extraction/page result schema, retries/index version, query-side paging and measured plans; bound network streams. Rebuild indexes as derived data with version fence, preserving originals. Roll back extractor version by rebuilding from files, not dropping user content. |
| WP9 — Responsibility extraction and delivery | F35–F37; contracts above | Medium; reduces long-term regression risk | Split services/UI behind stable tested interfaces, scoped events, production signer gate and CI. Run package-deploying integration checks only in a disposable AVD clone or after an independently verified full userdata backup; an isolated in-test directory does not isolate Flutter deployment/uninstall behavior. Update docs and real progress. Do not combine a large stylistic rewrite with schema/auth changes. Each work package passes full Dart/native tests and appropriate emulator checks before merge. |

### Rewrites worth considering, with boundaries

A **replacement of the native widget recurrence algorithm with a dated projection consumer** is preferable to accumulating exceptions in two engines (WP6). A **replacement of ad hoc sync orchestration with one owned coordinator** is justified by lifecycle, token and lease defects (WP3). A **storage/generation coordinator** is necessary (WP2). These are bounded subsystem rewrites with compatibility adapters, not a rewrite of the application, design system or navigation animations.

For LibraryStore and library_shell, incremental responsibility extraction after invariant tests is safer than starting over. For rich text, replace the span transform first; choose a larger document engine only if actual editing requirements exceed a tested interval model. For search, do not migrate to FTS merely because the current engine uses custom tokens: measure recall/query plans and define matching/phrase/Unicode behavior before a schema/index change.

### Migration/rollback rules for all packages

- Maintain representative historical DB and archive fixtures and a declared support floor. Test fresh creation and every supported upgrade path.
- Snapshot/copy before destructive transformation. Never mutate original archive or sole user binary to attempt repair.
- New constraints require auditing/repairing existing invalid rows before enforcement; report unrecoverable records rather than silently deleting them.
- Pointer publication is the durable commit boundary. If any post-publish UI/cache refresh fails, recover the committed generation; do not close the active DB and report the operation as safely rolled back.
- Validate migrations with `integrity_check`, `foreign_key_check`, row/content hash invariants and full cross-feature counts, not SQLite integrity alone.
- Archive and widget versions need forward/backward behavior. Missing optional legacy data must not become permission to erase current data during merge.

## 7. Security, privacy and performance assessment

### 7.1 OWASP MASVS mapping

This is a source assessment mapped to the [OWASP MASVS control groups](https://mas.owasp.org/MASVS/), **not a MASVS certification or penetration test**.

| Group | Evidence/positive controls | Gaps or further verification |
|---|---|---|
| STORAGE | App-private support/files; Android auto/cloud/device-transfer backup excluded (`AndroidManifest.xml:13–15`, `data_extraction_rules.xml`). FileProvider restricted to `cache/outgoing/`, exported false. | Local DB/files are plaintext within sandbox; acceptable protection level requires threat model (device compromise/shared device). Temporary decrypted/plain export copies and outgoing files need retention/crash tests. F01/F03 affect availability/integrity. |
| CRYPTO | AES-256-GCM chunks, `Random.secure` salt/nonce, per-chunk AAD; existing wrong-password/tamper tests. | F06 parser bounds/framing; benchmark passphrase KDF and cancellation. No claim of broken AES or guaranteed secure deletion of plaintext temp. |
| AUTH | Official Google Sign-In/API libraries, centralized read-only scopes; no hardcoded private credential or observed token logging in reviewed auth code. OAuth client ID is public configuration. | F15/F17/F18/F23. Review account provenance, revoke/offline disconnect and headless native authorization. Scope minimization: roster scope is used for teacher labels, and Drive read-only is broader than attached file IDs alone. Obtain real consent/grant evidence. |
| NETWORK | Google API clients use normal HTTPS transport; no custom insecure certificate override found in runtime code. | No release TLS interception/merged-manifest validation performed. Absence of certificate pinning alone is not a demonstrated vulnerability. Unknown-size downloads need streaming byte caps/timeouts/cancellation (`google_classroom_clients.dart:286–299`). |
| PLATFORM | Non-exported reminder receivers; immutable PendingIntents; FileProvider read grants. Native `internalFile` canonical validation (`MainActivity.kt:501–504`). Incoming copy has per-file/batch/space limits (`464–498`); save destination is reread/checksummed (`380–410`). | Exported activity intentionally accepts shares/deep links: fuzz external input, URI providers, activity recreation and permission revocation. F28 route contracts. Verify release merged manifest rather than only source manifest. |
| CODE | Sound null safety, analyzer clean, dependency lock present, substantial local tests. Archive traversal/duplicate/symlink/checksum defenses in `backup_service.dart:644–737`. | Unsafe map/cast boundaries remain; F06/F08/F35. Native code excluded from analyzer. Dependency advisory result below has limited coverage. |
| RESILIENCE | Private storage, checksums and staged publication provide basic integrity safeguards. | Debug-signed release fallback F36; no root/tamper resistance evaluation. Such controls require threat model and are not automatic requirements for an offline study app. |
| PRIVACY | Local OCR/extraction, optional Classroom connection, backup scope distinctions; plain backup disclosure exists. | Define notification lockscreen redaction (class title/room in `ClassReminder.kt:191–220,266`), widget visibility on shared launchers, file retention, account deletion/disconnect policy. This is a product/privacy decision, not a proven unauthorized disclosure exploit. |

[Android's FileProvider guidance](https://developer.android.com/privacy-and-security/risks/file-providers) supports narrow exposed directories and minimal URI grants. The current outgoing-only provider is a positive control; do not report a blanket arbitrary-file exposure solely because sharing exists.

An OSV query batch was sent for **114 locked hosted Pub package/version pairs**; it returned no vulnerability records. This does not cover Maven/Gradle dependencies, bundled PDFium/ML Kit/native binaries, package provenance, undisclosed issues or runtime configuration. A production SBOM/advisory gate must include those ecosystems. No dependency upgrade was applied or justified solely by being older than latest.

### 7.2 Performance: observed work versus unmeasured impact

**Source-confirmed work:** startup walks old generations/temp/current binary references before ready store; broad notifications trigger unrelated feature work; import streams bytes through SHA-256/copy verification/MD5; search performs bounded prefix/infix vocabulary queries, length-based fuzzy candidates and per-candidate page fetches; reader fallback find loads page texts; indexer tokenizes/writes on the UI isolate; backup encryption uses the installed cryptography implementation on the caller's isolate. ZIP processing and substantial fuzzy scoring already use worker isolates. The installed cryptography PBKDF2 has periodic async yields, so calling it asynchronous does not imply native/off-isolate computation or a permanently blocked isolate ([package documentation](https://pub.dev/packages/cryptography)).

**Not measured:** cold/warm time-to-interactive, frame-time p50/p95/p99, 60/120Hz missed frames, resident/peak memory, sustained OCR battery/thermal use, native engine leaks, database query timing or production APK size. Debug emulator launch/screenshot timing is not release performance. Historical profile scripts/results do not establish current performance. Existing APK file sizes were observed: debug 267,119,716 bytes, profile 96,163,553, release 117,780,641; they are existing artifacts of different dates/configuration, not new comparable build results.

**Required profiling matrix:** physical mid/low-tier Android in profile/release; cold/warm start with 0/100/1,000+ documents; 250MB PDFs and scanned PDFs, large images, malformed/encrypted documents; 10k/100k+ token vocabulary; 1/100/500-page reader search; 120+ favorites; long notes/format spans; concurrent download/OCR/scroll; background/resume and low-storage/low-memory. Record device/API/build hash, UI/raster timelines, heap/native RSS, query plans/counts, bytes/read and cancellation latency. Optimize based on captured bottlenecks, not inferred complexity alone.

**Search-specific residual correctness:** candidate caps can exclude high-ranked documents before final ranking, typo candidates are alphabetically capped and phrase verification only sees selected pages; truncation is exposed but full recall is not guaranteed. Unicode normalization removes common diacritics and lowercases but does not establish a complete NFC/NFKC/locale folding contract (`models.dart:50–54`). `snippetAround` maps normalized offsets to original strings without an explicit offset map; normalization length differences and surrogate boundaries need fixtures. These are unverified matching requirements/edge risks, not fabricated confirmed Unicode data-loss findings. Define desired behavior before replacing tokenization or ranking.

## 8. Verification baseline and evidence

### 8.1 Commands and actual results

Environment: PowerShell, Flutter **3.47.7**, framework `abaf9c5237`, Dart **3.13.5**, JDK path `D:\SDK\java\jdk-17.0.20.1+1`. Baseline commit `c4fbc30`, branch `main`. Initial worktree: six deleted tracked reference images in `Fresh REF`, four untracked `screenshots/audit-*.mp4` recordings. These were pre-existing and preserved.

Commands executed (routine file reads/searches omitted from this ledger):

```powershell
Get-Location
git status --short
git branch --show-current
git log -1 --format='%h %s'
rg --files # scoped inventory plus hidden instructions/tooling searches
$env:JAVA_HOME = 'D:\SDK\java\jdk-17.0.20.1+1'
$env:Path = 'D:\SDK\flutter\bin;D:\SDK\java\jdk-17.0.20.1+1\bin;D:\SDK\android\platform-tools;' + $env:Path
flutter analyze
flutter test --coverage
flutter --version
```

- **Analyzer:** exit 0, “No issues found! (ran in 15.3s)”. This checks the configured Dart scope; Android/reference exclusions apply.
- **Full default test suite with coverage:** exit 0, **131 tests passed**, approximately 1:19 test output elapsed. Output included nonfatal SVG warning `unhandled element <metadata/>; Picture key: Svg loader`. No assertion failure. Integration tests are not included in this command.
- **Coverage:** parsed `coverage/lcov.info`, 53 records, 6,893 hit / 13,193 reported executable lines (**52.2%**). Generated coverage is ignored; no test/source was added to repository.

| Selected module | Hit / reported lines | Coverage |
|---|---:|---:|
| LibraryStore | 481 / 575 | 83.7% |
| BackupService | 390 / 522 | 74.7% |
| Backup crypto | 136 / 141 | 96.5% |
| SearchEngine | 156 / 175 | 89.1% |
| Indexer | 23 / 173 | 13.3% |
| Sync service | 0 / 155 | 0% |
| Google adapters | 2 / 126 | 1.6% |
| Classroom scheduler | 4 / 27 | 14.8% |
| Deep-link router | 0 / 69 | 0% |
| Exam repository/editor | 0 / 28; 0 / 118 | 0% |
| Import UI | 5 / 395 | 1.3% |
| Backup UI | 1 / 401 | 0.2% |
| Reader UI | 315 / 895 | 35.2% |
| Timetable pages/time picker | 147 / 787; 0 / 161 | 18.7%; 0% |
| Widget snapshot builder | 44 / 68 | 64.7% |

### 8.2 Independent temporary diagnostics

Temporary files were written under the system temp directory, outside the repository. They imported actual application classes; they were **not committed tests or implementation changes**.

```powershell
& 'D:\SDK\flutter\bin\cache\dart-sdk\bin\dart.exe' --packages=D:\APP\.dart_tool\package_config.json $env:TEMP\studli-audit-probe.dart
flutter test $env:TEMP\studli_audit_probe_test.dart --reporter expanded
```

The pure Dart probe exited 0 and printed:

```text
TRAILING_BYTES_ACCEPTED: verified payload
ZERO_CHUNKS_WITH_NO_TAG_ACCEPTED: true (archive inspection still rejects empty ZIP)
LONG_SUBJECT_RENAME pass=0 attempts=1 collision=false
LONG_SUBJECT_RENAME pass=1 attempts=10 collision=true
```

The Flutter diagnostic suite exited 0, **3 diagnostics passed**. These assertions deliberately assert current defective behavior to establish evidence, not desired acceptance criteria:

- Actual merge restore published a generation without the inserted exam table/record or prior Classroom course.
- Two initialized stores sharing a database lost foreground theme after background-style single-key write.
- Actual `NoteTextController` dropped the surviving bold range after partial deletion.

Diagnostic source logic is described in F01/F02/F05/F06/F13 so implementation regression tests can invert the assertions. Never copy “expects broken behavior” diagnostics into production acceptance tests unchanged.

### 8.3 Native/build checks

Initial command from `D:\APP\android`:

```powershell
.\gradlew.bat :app:testDebugUnitTest --console=plain
```

It exited 1 before compiling: `java.io.IOException: Unable to establish loopback connection`. Inspection of `dev.ps1` found the repository's required JDK temporary-directory options; a second attempt used:

```powershell
$env:ANDROID_HOME = 'D:\SDK\android'
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:JAVA_TOOL_OPTIONS = '-Djdk.net.unixdomain.tmpdir=D:/SDK/java-temp -Djava.io.tmpdir=D:/SDK/java-temp'
.\gradlew.bat :app:testDebugUnitTest --console=plain
```

The final result of that retry and any subsequent native/device checks is recorded in the completion addendum below. No release APK/bundle build was performed. No production signer verification, fresh-install migration matrix, full integration suite, real Google account flow or physical-device profiling was claimed.



### 8.4 Device checks and native completion addendum

The emulator was initially stopped; that did not make it unavailable. After checking installed AVDs, `Studli_QA` was launched on port 5554 (no wipe, no fixture replacement):

```powershell
& 'D:\SDK\android\emulator\emulator.exe' -list-avds
Start-Process -FilePath 'D:\SDK\android\emulator\emulator.exe' -ArgumentList @('-avd','Studli_QA','-port','5554','-no-boot-anim') -WindowStyle Hidden
& 'D:\SDK\android\platform-tools\adb.exe' devices -l
& 'D:\SDK\android\platform-tools\adb.exe' -s emulator-5554 shell getprop sys.boot_completed
& 'D:\SDK\android\platform-tools\adb.exe' -s emulator-5554 shell am start -n app.studylibrary.study_library/.MainActivity
```

Observed `emulator-5554 device`, boot completed `1`, Android package version `1.0.0`, versionCode 3, minSdk26/targetSdk36. Running dark-mode viewport was 411×891. Installed APK SHA-256 matched the existing local `build/app/outputs/flutter-apk/app-debug.apk` exactly:

```text
d2077d512d1030a60e433ebffbb3e134e4ca64f18ccf82cb84ab0bbd61da6fdd
```

It is a **pre-existing debug APK**, not a newly built audit release, so this proves installed/local artifact identity, not a reproducible source→APK build for the audit. Do not extrapolate observed UI to all source-level defects.

Device actions and observations:

- Launched existing app, inspected Settings, Library, Schedule and existing scanned PDF page 3/6. Library had six subjects and 52 materials; no library reset or reference/fixture overwrite performed.
- Sent `am start -a android.intent.action.VIEW -d studli://app/notes/new app.studylibrary.study_library`; after settling, UI hierarchy and screenshot showed **Library**, reproducing malformed widget note action.
- Sent canonical `studli://app/note/new`; UI hierarchy and screenshot showed **New note · Not saved / Choose subject**, without creating/saving a note.
- Sent `studli://app/files/add`; hierarchy/screenshot showed **Library**, reproducing malformed widget import action.
- Opened timetable via URI and inspected class options; future class menu did not expose “Cancel today”, so no on-device cancellation mutation was attempted. F24 remains source-confirmed, not a falsely claimed device reproduction.
- Opened existing Continue PDF and waited for it to render; screenshot showed scanned content, page counter 3/6, reader chrome and no visible render failure. This is a reader smoke, not extraction/locked/relink/gesture proof.
- Initial screenshot immediately after startup was blank while launching; a later settled capture replaced it. No startup performance defect was inferred from this single debug launch.
- Scoped error log inspection returned no Flutter/Android fatal error output for the observed running app process during these smoke actions. This is not a full crash/ANR soak test.

All screenshots were captured using device file + `adb pull`, never a PowerShell binary stdout pipe, then opened with the image tool. Evidence files:

| Capture | Actual inspected state |
|---|---|
| `screenshots/full-audit-library.png` | Settled **Settings** page (filename retained from initial capture target) |
| `screenshots/full-audit-widget-note-route.png` | Library after invalid plural note route |
| `screenshots/full-audit-canonical-note-route.png` | Unsaved empty note editor after canonical route |
| `screenshots/full-audit-timetable.png` | Schedule with Friday Calculus and Saturday Physics |
| `screenshots/full-audit-widget-import-route.png` | Library after invalid file-add route |
| `screenshots/full-audit-reader.png` | Rendered scanned PDF page 3/6 |

Visual observations were limited to these dark-mode states: book illustrations had no obvious bounding-box halo; displayed book title/count margins were separated; navigation and reader controls appeared intact in the captured state. The light porcelain pill requirement, large text/orientation, scrolling extremes, interrupted springs and actual TalkBack operation were **not** verified by these stills. No UI implementation changed.

**Native retry final result:** `:app:testDebugUnitTest` with the `dev.ps1` Java temporary-directory options completed **BUILD SUCCESSFUL in 4m 29s**, 192 actionable tasks (45 executed, 147 up to date). JUnit XML `build/app/test-results/testDebugUnitTest/TEST-app.studylibrary.study_library.WidgetLogicTest.xml`: **9 tests, 0 failures, 0 errors, 0 skipped**, 0.102s test time. It compiled current debug native source and plugin dependencies; it was not a full APK/release assembly or instrumentation test. Warnings included AGP `android.newDsl=false` deprecation, future Kotlin-plugin compatibility notices for home_widget/workmanager, SDK/plugin deprecations and unnecessary Kotlin assertions/casts. Record these as upgrade compatibility work, not current test failure.

### 8.5 Authorization implementation note

For F15, the installed `google_sign_in-7.2.0/lib/google_sign_in.dart:243–254` documents `authorizationClient.clearAuthorizationToken(accessToken: rejectedToken)` after invalid-token response, followed by renewed authorization. The implementation session should use that invalidation path when appropriate, rather than only recreating a wrapper around the same cached rejected token. Preserve one-retry bound and cancellation/consent distinctions.

### 8.6 Final gate and Android core integration result

Final mandatory gates were executed again after report preparation: `flutter analyze` exit 0, zero issues (127.2s); exact `flutter test` exit 0, **131 passed** (1:09 test elapsed). The longer analysis wall time coincided with emulator/Gradle load and is not an application startup measurement. No application source changed between baseline and final gates.

A fresh targeted Android integration build/test then ran with the documented environment and Java temporary-directory options:

```powershell
flutter test integration_test/app_test.dart -d emulator-5554 --no-pub --reporter expanded
```

**Result: exit 0; 1 integration test passed, 0 failed**, approximately 40 seconds test execution after debug APK assembly (227.4s Gradle phase) and install (9.3s). This is the existing comprehensive core test, not all seven integration files. It used an isolated `studli-integration-<uuid>` directory inside the test, but the Flutter deployment lifecycle removed the original package data. The isolated test directory did not protect the normal emulator library; recovery is recorded below.

The executed assertions covered Android rejection of damaged selections, valid PDF/image imports, embedded PDF extraction and ML Kit image OCR, fuzzy search across both, PDF page/match rendering, large text without reported widget exceptions, page selection, favorite preservation, portable backup inspect/replace, file preservation, reopened-store warm resume, platform free space, rebuilding derived OCR, image extracted text, and locked PDF wrong/correct password handling with password absent from settings. Test source: `integration_test/app_test.dart:55–322`. It does **not** exercise the newly identified merge/exam/sync failure cases or actual Google/network/background alarms.

The test requested its own screenshot events, but their pixel buffers were not separately opened from this invocation; passing assertions are not a new visual approval. The six manually captured images in section 8.4 are the screenshots actually inspected. After testing, the original hash-verified debug APK was reinstalled using `adb install -r` and the normal app relaunched. The test deployment had already removed the original app data; reinstall alone did not recover it. The generated local Flutter APK artifact was restored to that same original file. This restoration concerns build/device artifacts, not application source.

Flutter's Android invocation selected Android Studio's bundled JBR for Gradle despite `JAVA_HOME` in the shell, as observed in process command lines. Direct Gradle unit-test invocation used the configured Java environment. Record/pin the actual selected JDK in CI rather than assuming `JAVA_HOME` alone controls Flutter's choice.

Residual-status refinement: native OCR/PDF/locked-reader and backup **happy paths now have fresh-checkout integration evidence**. Controlled failure injection, other integration files, real Google flows, multi-engine races, reminder horizon/OEM delivery, release signing and physical profiling remain outstanding exactly as specified. Earlier notes that these were absent from the default baseline describe that baseline, not a claim they could never run.



### 8.7 Verification side effect and emulator recovery — explicit limitation

The Android integration command successfully tested current code, but its Flutter deployment/teardown lifecycle removed the normal installed app data: after reinstalling the preserved APK, the application showed onboarding and a newly created empty library. The audit agent should have taken a complete **device userdata backup before package deployment**; the test's own isolated root was insufficient. No explicit `pm clear` was issued, but the effect still occurred and is not attributed to an application data-loss defect.

Recovery actions and evidence:

- Attempted loading the pre-existing emulator `default_boot` snapshot; it failed with `different renderer configured`. The emulator was cold-booted without snapshot loading/saving. No further snapshot recovery is claimed.
- Preserved the post-test emulator userdata QCOW2 outside the repository at `D:\_ref\studli-full-audit-recovery\userdata-after-integration.qcow2` before further recovery, and copied the original user-saved backup there as `saved-backup.zip`. These are recovery artifacts, not repository source or new published backups.
- The shared-storage file `/sdcard/Download/studli-audit/Studli-backup-2026-10-20 (2).zip` remained available. Its manifest reported **library scope, 6 subjects, 52 materials**; records included **one timetable term and two classes**. Backup preview showed **8 favorites**, creation time **2026-10-20 20:36:12** in the displayed device timezone.
- Used the normal onboarding “Restore a saved library” flow, selected that saved archive, chose replacement of the **empty** new library, and observed successful result **52 added / 0 skipped / 6 subjects / 8 favorites**. Completed setup without adding new subjects. UI hierarchy then showed **6 subjects · 52 materials**, Biology 48 and the long-named subject 4, matching the pre-test counts. Schedule's upcoming Calculus/Room D-1 was visible again.
- Captured and actually viewed `screenshots/full-audit-recovered-library.png` (dark, 411×891). This is a seventh audit screenshot. The original hash-verified application APK is installed and the normal Library is running. Derived search text is rebuilding as intended after restore.

**Recovery is not an exact pre-test-state guarantee.** The available archive is library-only, from the prior day: later drafts, settings, resume/continue pointers, private app preferences, Classroom/exam metadata excluded by F01, permissions and newer edits cannot be certified recovered. Do not describe the emulator data as untouched or perfectly restored. Repository source/dependencies/migrations and the pre-existing Fresh REF deletions/recordings remained unchanged. This deployment isolation gap is added to WP0/WP9/F37 verification guidance; future runs must use a disposable clone or a complete validated pre-run device snapshot/backup.


## 9. Dedicated coverage review and residual risks

### 9.1 Coverage review performed before finalization

The final coverage pass checked module inventory against assigned/source inspection, real call sites, default test coverage and cross-feature consumers. Independent reviews were used under the app-engineering skill's review requirement; reviewers made no source changes. The report itself received an independent Classroom/evidence review, which corrected private/public notifier wording and the intentional remote-revision policy classification.

| Coverage slice | Inspected files / boundaries | Remaining evidence gap |
|---|---|---|
| Core — all 8 files | `models`, `library_store`, `indexer`, `search_engine`, `backup_service`, `backup_crypto`, `platform_bridge`, `app_failure` | Historical DB migration matrix, process-kill recovery, exact Android SQLite plans/version and extraction failure fixtures not executed. |
| Entry | `main.dart`, boot/ready/error and lifetime ownership, theme/cache propagation | Disposal during boot/error retry and physical cold-start timing not reproduced. |
| Classroom — all 10 files | Config/models/controller/page/Google adapters/failures/scheduler/diff/repository/service; exact installed auth wrappers | Live Google account/scopes, headless authorization, API failure/revision/export edge cases untested on device. |
| Timetable — all 7 files | Models/occurrences/repository/CSV/reminders/pages/picker; term/parity/overrides, native alarm mapping | Real-date cancellation device case, multiweek closure and exact-alarm OEM behavior pending. |
| Exams — all 3 files | Models/repository/sheet, lazy schema, navigation, backup and widget projection | No production exam fixture UI automation; concurrency/date-picker tests required. |
| Services — all 3 files | Router, snapshot builder and publisher; every native URI producer and deletion/date model | F38 discovered here; serialized publisher delay tests and launcher-host behavior pending. |
| UI critical paths | `library_shell`, `reader_page`, `note_editor`, `search_page`, `import_page`, `backup_pages`, `settings_page`, `onboarding`, `subject_forms`, `continue_card`, `motion_image_viewer` | Missing/corrupt/locked/relink, IME, interruption, huge list and lifecycle matrix remain beyond sample smoke. |
| UI components | `motion`, `nav_bar`, `design`, `app_icon`, `cold_launch`, `opening`, `tea_cup`, `material_row`, `book_shelf`, `subject_book` | Targeted lifecycle/gesture/accessibility review and default suite; not exhaustive animation/pixel/performance approval. |
| Android native | MainActivity, BackupReminder, ClassReminder; all widget Kotlin providers/renderers, DeepLinks/clock/logic/snapshot/updater/scheduler; manifests, backup/share XML, layout/provider configuration | Nine native pure logic tests pass; RemoteViews rendering, permissions, provider attacks and activity recreation require instrumentation. |
| Tests | All 22 default test files inventoried/executed; core/regression/notes/navigation/visual/timetable/widget/sync/crypto assertions traced against risks; seven integration files + driver inventoried, core integration inspected | Integration suite not included in default baseline; targeted core integration attempt is recorded in final addendum. Default suite does not prove native OCR/network/alarms. No fuzz/property or supported-schema matrix detected. |
| Build/config/docs/tooling | Pubspec/lock/analyzer, Android Gradle/settings/proguard/shim, gitignore, launch/dev script, active instructions and state/docs, QA/profile/fixture/icon scripts inventoried/targeted review | No tracked CI. Historical storyboard/reference/generated assets are not independently security audited executables; full third-party source audit/SBOM still needed. |

Cross-feature interactions specifically rechecked: restore↔exams/Classroom/tombstones; settings↔background disconnect; relink↔hashes/index/reader/bookmarks; soft deletion↔widgets/search/remote memory; timetable epoch dates↔backup/native projection; native URIs↔router pagination; note span offsets↔validation/persistence; controller shutdown↔progress/import; app resume↔cache/clock/reminders. This pass found F38 and confirmed that weekday-shaped tests hid F24. It also ruled out reporting FileProvider as broadly exposed and avoided calling a dormant emulator unavailable.

### 9.2 Unresolved decisions and hypotheses

- **Remote revision policy (F21), mapping policy (F22), and Favorites widget meaning (F27)** require product decisions before implementation. Current behavior is documented above; do not invent desired destructive semantics.
- **Replace/merge account semantics:** determine whether Classroom metadata should be retained only locally, reset on replace and always bound to explicit account ID. Native Google state and portable archives must not silently impersonate an old connection.
- **Headless database ownership:** scheduler comment claims a shared process instance; real plugin source/engine behavior must be tested with concurrent foreground/background handles. Do not “fix” it by unconditionally closing shared DB or by leaking every owned background handle.
- **Oversized/corrupted remote responses:** streaming download currently lacks enforced response byte cap/timeout/midstream cancel. Unknown-size preflight uses an estimate. Add controlled oversized/slow/erroring-stream tests and actual storage-pressure behavior; no disk-exhaustion device attack was executed.
- **Google-native exports:** Drive metadata `size`/checksum may describe source rather than exported PDF; verify exact API behavior/fixtures before applying binary equality checks to exports. This is a question, not a confirmed broken-export claim.
- **Search recall/Unicode/phrase semantics:** define required corpus languages, composed/decomposed text behavior, punctuation, quoted phrase/page policy, ranking and truncation UI; measure before schema rewrite. No blanket multilingual search/OCR claim is justified.
- **Index retries and rebuild:** define content/index version, stale job rejection, blank vs failed page, complete vs partial UI and password lifetime. Pending jobs should be recoverable without preserving credentials/passwords.
- **Resource and lifecycle ownership:** bootstrap opened store/indexer disposal, per-item notifier retention, reader native document sharing during `indexOpened`, activity result recovery and temporary file retention need controlled lifecycle tests. No memory leak magnitude or low-memory crash rate was measured.
- **Notification privacy and local encryption:** decide threat model for shared/locked devices. Device sandbox plus optional archive encryption is not end-to-end confidentiality against a compromised OS. Avoid adding biometric/SQLCipher/root detection without an actual requirement and migration plan.
- **Release surface:** production Google/OAuth signing setup, release merged manifest/TLS, certificate/signing, native dependency advisories, ABI distribution and store policy verification remain external gates. No claim of Play readiness.
- **Visual/accessibility:** dark-mode smoke and selected widget tests do not establish screen-reader usability, large text/light theme/orientation, gesture conflict freedom, spring quality or refresh-rate performance.

The audit is a repository-wide engineering blueprint with explicitly bounded runtime evidence. The implementation session should begin with WP0/WP1 preservation tests and use this report's per-finding contracts, rather than repeating a general scan or applying all recommendations as one unreviewable refactor.
