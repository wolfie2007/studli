# Studli — Master Project State & System Architecture
**Proposal closing revision (2026-10-30):** Moved and tightened the expected outcome to the final storyboard page. The seven-page PDF's affected pages were rendered and inspected. No app source or screen inventory changes. Flutter analyze: 0 issues; initial concurrent test hit a Windows SQLite DLL lock, and the sequential retry passed 354 tests.

**Proposal ending review (2026-10-30):** Reviewed report typography and final sections; no PDF or app UI/source changes. The report currently places expected outcome before the storyboard; a final outcome after the storyboard would provide a stronger close. Flutter analyze: 0 issues. An initial concurrent test run hit a Windows SQLite DLL lock; sequential retry passed 354 tests. Screen inventory unchanged.

**Proposal visual revision (2026-10-30):** Removed the cover's top strip, strengthened the title hierarchy, added a denser faded Studli icon pattern and refined cover typography. Replaced the architecture diagram and added a study-session flow graphic. Seven-page PDF rendered and inspected; app screens and source unchanged. Flutter analyze: 0 issues; flutter test: 352 passed.

**Proposal detail and independent review (2026-10-29):** Expanded the seven-page proposal with concrete Flutter architecture, interaction/motion, accessibility and quality assurance practices; redesigned cover hierarchy and retained the storyboard. An independent GPT-6.1 Sol review inspected all seven pages and identified continuation, tense and testing gaps; the applicable findings were addressed while preserving the user's direct writing preference and avoiding an invented schedule. Final changed pages rendered and inspected. No app source or UI changed. Flutter analyze: 0 issues; flutter test: 352 passed.

**Proposal layout revision (2026-10-29):** Reflowed report text into a six-page PDF with consistent aligned table cells and row padding, natural page transitions, and dedicated storyboard pages. Retained cover and screen captures; no app UI/source changes. Rendered and inspected the final pages. Flutter analyze: 0 issues; flutter test: 352 passed.

**Proposal defence revision (2026-10-29):** Added supplied Air University logo, strengthened the cover icon pattern, removed page headers, decorative section labels and references, aligned text rows, and clarified architecture, local data, offline recovery, scope and acceptance checks after an independent instructor-style review. Fresh light-mode QA emulator captures show a six-subject shelf with ink/orange covers, five sample materials across PDF/note/image and a full-page sample PDF. Sample records and files were placed only in the separate ProposalPreview Android user; owner user restored, ADB non-root. Eight PDF pages rendered and inspected. App source and screen inventory unchanged; flutter analyze 0 issues, flutter test 352 passed.

**Proposal cover and storyboard (2026-10-29):** Rebuilt cover using scattered, softly tinted project SVG icons. Captured six fresh light-mode onboarding, library, subject and reader screens on emulator-5554 using the Studli_QA AVD and a separate ProposalPreview Android user; six subjects and one sample lecture PDF were created there. Original owner library was not reset; switched back to user 0 and restored non-root ADB. PDF cover and storyboard pages rendered and inspected. No app source or screen inventory changes; analyzer 0 issues and full Flutter suite 352 passed.

**Proposal cover and copy update (2026-10-29):** Added the supplied university, instructor and team details; revised feature descriptions to explain user benefits directly, including class and room notifications. Inspected revised PDF cover and affected pages; no app screen or source changes. Flutter analyze: 0 issues; flutter test: 352 passed.

**Proposal revision (2026-10-29):** Rebuilt the Mobile Computing Lab proposal as an eight-page report with a revised cover, expanded scope, UX principles, technology and testing plan, and six storyboard screens covering onboarding through reading. Used inspected existing captures because the emulator system image remains unavailable. No app screens or source changed. PDF pages rendered and inspected; flutter analyze reported 0 issues and flutter test passed 352 tests.

**Proposal report (2026-10-29):** Created output/pdf/Studli_Project_Proposal.pdf, a five-page Mobile Computing Lab proposal with cover, objectives, features, offline-first architecture, storyboard, private repository link and references. Project screen inventory and app code are unchanged. Existing library, subject and reader captures illustrate the planned journey. Fresh emulator captures were unavailable: Pixel_7a could not start because its Android 36.1 system image directory is missing. PDF pages were rendered and inspected. Verification: flutter analyze reported 0 issues; the full flutter test suite passed 352 tests.


**Current remediation (2026-10-21):** F01–F38 and WP0–WP9 implementation is recorded in [STUDLI_REMEDIATION_TRACKER.md](docs/audits/STUDLI_REMEDIATION_TRACKER.md), with per-finding evidence and external verification limits. Schema v8 owns exams and extraction outcomes; storage commands coordinate across connections/engines, restore retains all local durable features on merge, and account/sync/reader/timetable/widget boundaries have regression coverage. Current verification supersedes the historical status below; exact final results are appended in the remediation session record. The original [full audit](docs/audits/STUDLI_FULL_AUDIT.md) remains unchanged as the specification and incident history.

**Last Updated:** 2026-10-26
**Session 66 — Spinner board and readable B&W scans (2026-10-26):** Replaced the finger-based Roulette design at the owner's explicit request and added actual reversible black/white PDF output plus native scanner cleanup. Full record and primary-source research: [STUDLI_SPINNER_SCAN_2026-10-26.md](docs/audits/STUDLI_SPINNER_SCAN_2026-10-26.md). Prior emulator/baseline waiver remains in effect; no ADB, installation or device-state changes.

- **Roulette:** one coloured equal-sector spinner, fixed pointer, editable players and Spin wheel/Spin again. Removed touch/join/lock/mode complexity. One immutable random draw controls an analytically correct five-turn landing; 3.6-second cubic deceleration rotates a cached painted layer. Repeated taps, interruption, reduced motion, duplicate names and resize behavior are covered. Landscape positions the action beside the board, and enlarged text remains usable. Hub mark now matches the wheel.
- **Scan:** switched Google's scanner to FULL to expose ML shadow/stain cleanup; result view adds Original/B&W. B&W renders scanner-owned pages off main, thresholds local illumination, and streams losslessly compressed one-bit PDF pages at original point dimensions. Bounded per-page raster memory and a 200-page cap avoid retaining a whole-job bitmap collection; no new SDK/package or schema. Selected output drives save/share/subject import; viewer shadows remain disabled.
- **Recovery/ownership:** original capture bytes, title and source time remain retained. Transactional receipt changes protect current+original from cleanup, roll back every preference on commit failure, and reject stale jobs. Original restores exact bytes; old derived outputs are retired. Post-commit cleanup cannot turn a successful publish into deletion. PDF preview opening/reload owns its native document until async completion, including rapid filter switches. A faint-handwriting comparison warning remains in optional help.
- **Verification:** focused behavior/render checks **27 passed**; independent PDFium decode/render probe **1 passed**; `flutter analyze` **0 issues**; full `flutter test` **352 passed** (2:07); Android native tests **36 passed** including six adaptive-ink/PDF tests and six receipt-transaction tests; debug assembly successful (4:36), not installed. Native receipt tests cover exact restoration, complete rollback, stale results, dual-file cleanup, discard and legacy receipts. Logs/previews under `build/spinner-scan/`; formatting/whitespace checks clean.
- **Screen/copy inventory:** Roulette board/editor/spinning/result; Scan Original/B&W/applying/error/restore with existing preview/output flows. Eight obsolete finger/mode/roster text roles removed; validation, destructive/privacy/recovery/accessibility and faint-mark advice retained. Real-font desktop renders inspected across light/dark, 320 dp at 1.3×/2× and short landscape. Synthetic PDF pixels are verified; real capture/ML-cleaning quality, normal-speed device motion, physical performance and Android process/storage-fault behavior remain unverified. Independent design review plus separate final adversarial source pass; no independent final code approval claimed. Owner work and `Fresh REF` preserved.

**Session 65 — Expanded Tools upgrade (2026-10-25):** Implemented the owner's approved expanded scope after Session 64's review. Full implementation/evidence/copy inventory: [STUDLI_TOOLS_UPGRADE_2026-10-25.md](docs/audits/STUDLI_TOOLS_UPGRADE_2026-10-25.md). No emulator/ADB access, installation or baseline run, as requested; Android visual/motion sign-off remains deferred.

- **Roulette:** stable touch-field/status geometry, visible join progress, boundary/cancel removal, bounded stable seat IDs, normalized result positions, one immutable fair draw with a trajectory that reaches its chosen payer, reduced-motion/lifecycle behavior, 2–24 validated names, and a static bounded roster outside per-frame rebuilding. Removed duplicate mode/winner text; result and reset are explicit.
- **Scan:** typed receipt validation, persisted editable titles and correct filenames, duplicate-safe Save to subject through verified library import/copy, shadow-free preview, compact accessible identity, adaptive controls/landscape rail, actionable errors, operation-specific state, reentrant-confirmation prevention and real forced preview reload with async document ownership. Native receipt commits now run on a serialized worker with owner generations; preference access is synchronized and Android Back registered once. Saved library copies survive scanner-file replacement. Existing library duplicate titles are deliberately preserved.
- **Imposter:** direct seat/name editing with focused fields, responsive player count/setup, saved category, privacy readiness/retry, duplicate seat identity, explicit Hide & pass, rotating discussion starter, group accusation/caught-or-escaped resolution, replay and fresh per-stage/player scroll positions. Word pool 48 → 96; recent-eight avoidance remains session-local. Secret-role state remains ephemeral and hides immediately on lifecycle loss.
- **Screen inventory:** redesigned Tools hub; Roulette fingers/join/selection/payer and names/validation/payer; Scan entry/help/recovery/capture/preview/rename/save-share/subject-save/actions/errors; Imposter setup/name editing/privacy readiness/handoff/reveal/discussion/suspect choice/outcome/replay. Shared tool surfaces remain feature-local; no schema, dependency, permission or shell architecture change. Six visible text/control roles removed; destructive/privacy/first-use/validation/recovery/accessibility copy retained with reasons in the report.
- **Review/verification:** independent review corrections include escaped pointer eligibility, stale errors, duplicate identities, unbounded names, synchronous native finalization, field shifting, cached retry, late PDF ownership, result-scroll carryover, enlarged-text wrapping and progress semantics. Final sequential checks: `flutter analyze` **0 issues** (15.9s); full `flutter test` **352/352** (2:00); focused behavior/render journey **27/27** (15s), all exit 0. Android unit suite **24 passed** (5 scanner tests); debug APK assembly succeeded (3:01; subsequent assembly 2:35) and was not installed. Final suspect-heading copy was subsequently tightened and verified by Flutter tests/renders. An overlapping intermediate launch hit a Windows SQLite DLL lock; it was discarded and replaced by the successful sequential run. Logs: `build/tools-upgrade/serial-*.log`, `native-build.log`, `final-apk.log`, `final-render.log`.
- **Visual evidence/limits:** real-font desktop Flutter renders cover 12 states × 5 light/dark/1.0×/1.3×/2.0× configurations (390×844, 320×700, 640×360), with image inspection and layout corrections. Generated fixture PDF/platform mocks establish widget behavior, not actual Google capture quality, secure-window pixels, native dialogs, on-device animation smoothness, performance or process/storage fault recovery. `Fresh REF` and unrelated owner work preserved; scratch/evidence artifacts confined to `build/tools-upgrade/`.

**Session 64 — Deep Tools review before upgrade (2026-10-25):** Read every line of all six Tools feature files (1,606 lines / 54,269 bytes), all three scanner native files and their file tests, both tool test suites, and related bridge/navigation/theme/motion/reader paths. Independent source review corroborated eight engineering findings. Full findings, evidence, screen/state inventory, redesign contract and regression matrix: [STUDLI_TOOLS_REVIEW_2026-10-25.md](docs/audits/STUDLI_TOOLS_REVIEW_2026-10-25.md).

- **Root causes:** Scan inherits pdfrx's default page shadow; successful recovery/discard leaves stale error state; scan confirmations lack a reentrancy reservation; Roulette retains escaped pointers and eagerly rebuilds unbounded names; Imposter duplicates lack seat identity; scanner receipt finalization performs synchronous storage on main; Android Back is registered twice. Interaction gaps include invisible lock timing, a selection trajectory disconnected from its winner, misleading Hide role/Scan options actions, oversized generic layouts, and incomplete document/game completion flows. These are review findings, not repaired behavior.
- **Evidence:** Three observational widget probes reproduce stale recovery error/action, out-of-field finger eligibility and eager construction of 150 named participants. Source: `tool/audits/tools_review_probe_test.dart` (intentionally outside the normal suite; passing means current defects were reproduced). Four existing image artifacts inspected: Tools light, Roulette fingers/names at 320 dp / 2×, Scan entry at 320 dp / 2×. Historical captures do not establish current on-device correctness. No new emulator/ADB access, captures, builds or deployment; the owner explicitly waived emulator work and the baseline step.
- **Verification:** End-of-review `flutter analyze` exit 0 / no issues (18.0s); full `flutter test` exit 0 / **343 passed** (2:04); observational probes 3/3; diagnostic source formatting unchanged. Logs under `build/tools-review/`. Full suite emitted an SVG metadata diagnostic and still passed. Native capture/lifecycle/storage fault behavior, motion quality and profiling remain unverified.
- **Scope/screen inventory:** Existing Tools hub; Roulette fingers/names/locked/result; Scan entry/recovery/preparation/preview/export/options; Imposter setup/names/handoff/discussion/result remain unchanged. No production UI edits, 0 visible strings removed, no schema/dependency/permission changes; owner work and `Fresh REF` preserved. Review phase is complete; upgrade implementation awaits the requested current-scope-versus-expanded-flow answer under the invoked app-engineering intent-clarification rule. No UI polish/completion claim.

**Session 63 — Tools implementation (device verification partial):** Added exactly Bill Roulette, Scan to PDF and Imposter Game under Tools. New destination order: Library, Favourites, Tools, Settings. `lastDestination` stores stable enum names; legacy `lastTab` is read only (0/1 → Library, 2 → Favourites, 3 → Settings), so new Tools selections cannot migrate again. Existing Library/Favourites/Settings restoration keys retain their prior meaning; Tools has its own key. Portable backups exclude both navigation keys and retain current local navigation. Search remains the existing engine/UI as a secondary route, including subject scope and `studli://app/search`; favourites widgets still map correctly. External navigation consults root and nested route guards before changing the shell and never queues a rejected link. Tool pages preserve list position on return.

New screen inventory: Tools root; roulette finger field / named picker / locked draw / result; scanner entry / preparation / recovery / retained PDF preview / export / scan options; game setup / optional names / private handoff / discussion / deliberate result. Roulette/game selection logic is separate and uses `Random.secure()` in production with deterministic injected randomness in tests. Only game setup is durable; roles remain local to the round and hide immediately on lifecycle loss. Android FLAG_SECURE protects task previews; it intentionally blocks ADB screenshots during the game. Google ML Kit scanner 16.0.0 uses BASE_WITH_FILTER (gallery, auto crop/straighten, manual crop/rotate/reorder and reversible filters), with app-owned streamed PDF copies, structural validation, retained receipts, explicit discard/replace and independent PDF share/save. PDF MIME is explicit without changing backup/image MIME. Native result ownership, interrupted copy recovery, busy/reentrancy guards and generated-file-only cleanup were independently reviewed and corrected. No OCR text layer is claimed. Official SDK constraints: https://developers.google.com/ml-kit/vision/doc-scanner/android and https://developers.google.com/ml-kit/vision/doc-scanner .

Verification is still in progress; baseline analyzer passed with 0 issues (14.3s), baseline full suite 317 passed. An intermediate analyzer passed with 0 issues (14.7s). Initial new tests exposed stale destination assertions and harness errors (zero MediaQuery size, missing host PDF cache setup); these were corrected, with final gates pending. An interrupted full run is not a pass. Android debug build succeeded and was installed with `adb install -r`; normal app data was backed up to host temporary storage first, with no integration deployment or resets on the normal AVD. Existing unrelated Classroom/docs/reference work remains intact. Screenshots are under `screenshots/tools/`; final exact evidence, copy accounting, size status and remaining device limits will be recorded at closeout. Comparable signed release size is unmeasured (`android/key.properties` is absent); no signing bypass or production publication occurred.

**Session 62 — Campus-network/VPN feasibility (2026-10-25):** Owner asked about VPN or VPN-free access through campus social-media blocks. Researched official Android/Google Play/Google DNS/Cloudflare documentation and IETF blocking analyses. [Feasibility memo](docs/audits/STUDLI_NETWORK_ACCESS_FEASIBILITY_2026-10-25.md): encrypted DNS can help DNS-only interference but cannot change blocked destination IPs; app-local DNS does not affect other apps. Full VPN/proxy needs accessible external routing and ongoing operations; no universal unblocking guarantee. Android consent/one-VPN constraints and Google Play core-functionality eligibility require evaluation before integration. No campus behavior, VPN costs/size, or Pakistan legal conclusion asserted. Three locked tools remain Bill Roulette, Scan to PDF and Imposter; no fourth tool approved. Research only; no production code/UI/network configuration changes, 0 visible strings removed. No new runtime tests or emulator QA; Session 59 remains latest observed 0 analyzer issues / 317 passed.

**Session 61 — Scope correction: three tools (2026-10-25):** Owner explicitly dropped Listen to Readings. Current locked scope is Bill Roulette, watermark-free Scan to PDF and offline one-phone Imposter Game. Corrected [research/budget](docs/audits/STUDLI_TOOLS_PRODUCT_RESEARCH_2026-10-25.md) and superseded the previous four-tool total. Provisional combined marginal release-download planning range is 0.7–2.2 MB including a shared Tools screen (rounded conservative budget ~1–2.5 MB), not a build measurement. Scanner's separately downloaded Play services components and produced PDFs are excluded. No app source/UI/schema changes, screen inventory unchanged, 0 visible strings removed. Existing Session 59 checks remain latest observed analyzer 0 issues / 317 passed; no runtime changes requiring repeat tests or emulator QA.

**Session 60 — Four-tool size/operating budget (2026-10-25):** Owner confirmed all four: Bill Roulette, Listen to Readings, watermark-free Scan to PDF and offline one-phone Imposter Game. Added a [budget table](docs/audits/STUDLI_TOOLS_PRODUCT_RESEARCH_2026-10-25.md) distinguishing provisional release-download budgets, separate Play services/voice storage, user-generated files, offline conditions, implementation effort and API/backend fees. Lightweight design planning envelope is roughly 1–3 MB total additional download including a shared hub; not measured. Only scanner SDK ~300 KB comes from a published vendor figure. System TTS avoids bundling a neural voice model; voice/scanner component sizes and actual RAM/battery/latency remain unmeasured. No production code/UI/schema change, 0 visible strings removed, screen inventory unchanged. Session 59 analyzer 0 issues / 317 passed remains the latest actual verification; not rerun for this research-only update, and no size build/profiling/visual claim.

**Session 59 — Scan-to-PDF feasibility and size research (2026-10-25):** Owner proposed automatic edge crop/scan -> PDF -> share/save with no watermark. Researched Google ML Kit Document Scanner, recommending native integration: published ~300 KB added app download size, while models/UI/logic download separately through Play services and occupy device storage. Exact Studli release delta and module-download size are unmeasured. On-device processing; first use may need internet; API 21+/1.7 GB RAM minimum, with current Studli minSdk 26. Existing PDF/share bridge fits, but non-image native Save currently uses ZIP MIME and needs an explicit PDF path during implementation. Full [feasibility note](docs/audits/STUDLI_TOOLS_PRODUCT_RESEARCH_2026-10-25.md). Corrected earlier skill-search mistake: app-engineering exists at `.opencode/skills/app-engineering/SKILL.md` and was read before source investigation. No app implementation, screen/copy changes, SDK addition, release-size comparison or scanner QA; existing owner changes preserved. Required repository checks completed: `flutter analyze` exit 0 / no issues (18.5s); full `flutter test` exit 0 / 317 passed (1:52). These verify current repository health, not the unimplemented scanner. No UI change, so emulator visual QA is not applicable.

**Session 58 — Tools research using products and official listings (2026-10-25):** Owner liked only bill divider/random payer and requested broader search beyond discussions. Added [product research](docs/audits/STUDLI_TOOLS_PRODUCT_RESEARCH_2026-10-25.md) using first-party app listings/documentation/repos. Current owner-liked concept is bill roulette/finger chooser (distinct mode from arithmetic splitting); new unapproved candidates are phone-to-laptop handoff, read-aloud of saved readings, and one-phone social play. Store install bands are explicitly global cumulative distribution, not Pakistani student demand. Screened out standalone carpool/marketplace services, generic calculators and presentation remotes with incompatible setup requirements; earlier rejected tools stay rejected. No implementation, screen inventory or visible-copy changes. No new runtime tests, visual verification or technical-feasibility claims.

**Session 57 — Tools-section product evaluation (2026-10-25):** Owner allowed campus-life and academic scope and proposed a section of 5–10 tools. Assessed the structure as reasonable while rejecting a fixed quota before demand is established. Added a provisional shortlist and selection gates to the [research memo](docs/audits/STUDLI_DAILY_DRIVER_FEATURE_RESEARCH_2026-10-25.md): split expenses/dues, common availability, direct copy-text extraction and later reference formatting. These are candidates, not approved implementation. Do not resurrect earlier rejected ideas or inflate tool count with duplicate features. No app code/UI change; screen inventory unchanged and 0 visible strings removed. No new tests or emulator checks apply to this product discussion; previous runtime results are not claimed as new verification.

**Session 56 — Pakistan-specific feature research (2026-10-25):** Owner rejected Class Kit and Study Desk and clarified all Pakistani universities/degrees, especially tech. Marked those proposals withdrawn in the [research memo](docs/audits/STUDLI_DAILY_DRIVER_FEATURE_RESEARCH_2026-10-25.md). Investigated Pakistani institutional artifacts (NUST LMS settings, AIOU 2025 typed/scanned submission rules, LUMS reading packages), a bounded 2026 Pakistani qualitative study, and recent FAST/NUST student accounts, clearly distinguishing anecdotes from representative evidence. Current candidates: practical submission/print-file preparation as an episodic utility; whole-problem-to-course-source retrieval as a study opportunity that must materially improve existing OCR/keyword search. Neither is declared a validated daily-retention winner. No app code/UI/schema change, screen inventory unchanged, 0 visible strings removed. Prior docs-only analyzer/full-suite evidence remains 0 issues / 317 passed; proposed behavior has not been implemented or verified.

**Session 55 — University routine/study research revision (2026-10-25):** Owner rejected the previous flashcard/short-question recommendation and clarified university audience plus no attendance or portal duplicates. Rewrote the [feature research](docs/audits/STUDLI_DAILY_DRIVER_FEATURE_RESEARCH_2026-10-25.md): recommend validating a Class Kit (working materials, personal class reminders, session notes/photos) and Study Desk (substantial notes/working linked to PDF source pages). Personal coursework actions and full-paper practice remain conditional candidates; generic planners, portal dashboards, automatic gap filling and standalone timers are rejected. Sources: current university learning guidance, Jisc higher-education survey and LiquidText product documentation; evidence does not establish student adoption. This revision supersedes Session 54's recommendation. Docs only; screen inventory unchanged, 0 visible strings removed, no emulator verification or implementation claimed. Prior checks in the same docs-only research work remain 0 analyzer issues / 317 tests passed; no new runtime change required another run.


**Session 54 — Initial feature research (superseded, 2026-10-25):** Proposed a retrieval-practice queue; the owner rejected it for the intended university workflow. Session 55 and the revised research memo replace that recommendation. Docs-only verification at that point: analyzer 0 issues; tests 317/317.

**Session 53 — Stable Classroom download progress (2026-10-25):** Fixed the GCR active-download notice jumping vertically as each file title changed. `_JobNotice` now lays out course, progress, current title, and transferred size as separate rows, with the course and varying filename constrained to one ellipsized line. This keeps the progress card's height independent of file-name length. No copy was removed; no schema, dependency, or platform configuration changed. `flutter analyze` reports 0 issues and `flutter test` passes **317/317**. Emulator capture before work showed the Library screen, not an active GCR download, so live download pixels could not be compared. Debug APK build was attempted three times but Gradle failed each time with `java.io.IOException: Unable to establish loopback connection`; emulator visual verification remains incomplete.

**Session 52 — Classroom Office files as PDFs (2026-10-25):** Implemented PPTX/DOCX saves using Google Drive v3 server-side copy conversion and PDF export. This supersedes the earlier investigation/initial v2 plan at the end of this file. The owner explicitly rejected download/re-upload and approved broader Drive permission for automatic conversion.

- **Root cause and implementation:** Office MIME types were excluded by the attachment/diff model and the downloader only exported native Google documents. Office sources now map to Google Docs/Slides target MIME types in `files.copy`, then stream PDF export into the existing validated import path. No Office source-byte download, upload fallback, renderer, new dependency or schema migration. Original metadata remains the version identity; PDF length/checksum/hash are treated separately, and existing snapshots/bookmarks remain intact.
- **Authorization and cleanup:** Ordinary Classroom/PDF authorization keeps its existing read-only scopes. The first actual Office save lazily requests full Drive permission for the bound account (arbitrary teacher originals cannot be assumed app-authorized by `drive.file`). Headless workers never prompt; missing conversion consent affects only Office items and does not trigger retry loops/global reconnect. Track both issued scope-specific tokens for invalidation and close the owned conversion client. Copies explicitly target My Drive root with `ignoreDefaultVisibility:true` and private app markers; only tracked copies are deleted. Age/owner/type/name/source checks recover abandoned copies on a later conversion; cancellation and cleanup work are bounded.
- **Evidence and documentation:** Official v3 conversion mapping: https://developers.google.com/workspace/drive/api/guides/v2-to-v3-reference (`files.copy`: target MIME replaces `convert`). Copy visibility/scopes: https://developers.google.com/workspace/drive/api/reference/rest/v3/files/copy . README documents the additional full Drive scope for OAuth consent configuration and the existing 10 MB standard PDF-export output limit. Independent review found no remaining must-fix after correcting scope/privacy/cancellation, both-token invalidation and background-consent handling.
- **Screen inventory/copy:** Existing Classroom review/save/course/reader routes, now including Office items and a short `PDF` output label. Removed one redundant explanatory sentence about Google Docs/Slides and two repeated size-status phrases in the two-file Office review fixture; retained size-unknown status because output size affects download/storage decisions, current-connection/saved-copy notice for transfer/data-loss consequences, and consent/recovery errors for permission recovery. No additional tagline/help paragraph.
- **Verification:** Initial targeted baseline 21 passed; new tests first reproduced unsupported Office files and original-byte download behavior. Focused request tests 14 passed; OAuth/SQLite integration tests cover both file types, no repeat conversion, changed source snapshots/bookmarks, one lazy consent/client lifecycle, copy/export failures, cancellation and stale cleanup. Normal Android QA review → save → course → actual PDF reader passed on `emulator-5554` with isolated storage and fixture Google responses; screenshots under `screenshots/office-conversion/` inspected. Final full-suite, analyzer, narrow-device and normal APK results are recorded in the closeout below.
- **Unverified boundary:** No live Google account conversion/consent or Office-format fidelity has been claimed. Emulator fixtures establish app behavior, not Google service behavior. Actual release APK size/RAM/latency changes have not been benchmarked. Owner references and unrelated settings preview edits preserved.

**Session 51 — Context-aware actions and interaction cost remediation (2026-10-24):** Remediated friction across 11 action surfaces (P0-1 through P2-11), removing redundant intermediate menus, repeated filter controls, duplicate actions, and unneeded confirmations.

- **Context-aware Subject Add (P0-1):** Primary add button and empty state CTA now follow the active tab: Notes tab opens NoteEditorPage directly with subject prefilled; PDFs tab opens a PDF-only document picker; Images tab opens the photo picker; All tab retains the 4-choice sheet. Dynamic CTA labels: "Write a note", "Add PDFs", "Add images", "Add material".
- **Unified Library Add (P0-2):** Replaced the 2-step add menus (addChoice) with a single sheet (addMenu): Import PDFs, Photos & screenshots, Write a note, Import a folder, divider, and Create a subject. Applied to Library shelf header, All Subjects, and Classroom sync.
- **Widget / Deep Link Intent (P0-3):** studli://app/import and the widget "Add files" action directly launch the system document picker into ImportPage without presenting an intermediate type sheet.
- **Reader Missing-File Direct Action (P0-4):** Tapping "Remove missing material" directly opens the destructive delete confirmation dialog (initialChoice: 'delete'), skipping the generic file actions sheet.
- **Instant Sort & Deduped Filters (P1-5 & P1-7):** Subject sort sheet now applies on tap and dismisses immediately without an unnecessary "Apply" confirmation button. Duplicate TypeFilters chips removed from both the Subject sort sheet and the Search filter sheet (inline type chips preserved).
- **Streamlined Timetable Class Menu (P1-6):** Removed redundant "Edit this class" (handled by row tap) and "Add another class" (handled by global button). Retained contextual actions: Cancel just today / Undo today's change and Delete.
- **Import Completion Navigation (P1-8):** ImportPage now routes directly to the saved subject via onOpenSubject after import completion, falling back to "Done" when launched from generic context.
- **Last-Used Subject Default (P1-9):** Notes created from Library root default silently to the last-used subject (verified against active database subjects), remaining editable via the subject chip.
- **Reader Menu & Dead Code Cleanup (P2-10 & P2-11):** Removed redundant "Hide reader controls" menu item from reader file menu; removed dead bookActions code.
- **Native Picker Narrowing:** Added pdfOnly argument to PlatformBridge.pick() and MainActivity.kt MIME type filtering.
- **Verification:** flutter analyze 0 issues; new comprehensive test suite test/context_actions_test.dart (11/11 tests passed).

**Session 50 — Backend services and Android runtime review (2026-10-24):** Completed a review of local storage/backup/recovery, imports/shares, authentication, Classroom/Drive, indexing/OCR/search, lifecycle, native workers/alarms/notifications/widgets, manifests, dependencies and release/CI configuration. Detailed inventory, evidence, 15 findings and repair/device matrix: [BACKEND_ANDROID_REVIEW_2026-10-24.md](docs/audits/BACKEND_ANDROID_REVIEW_2026-10-24.md). Review only; no production source/configuration changes.

- **Critical root cause (BA01/P1):** application-context WorkManager engines cannot use `study_library/platform`, registered only in MainActivity. This breaks twelve-hour timetable replenishment and Classroom auto-save's free-space check. Foreground behavior and mocked tests conceal the defect. Move application-context operations into an engine-registered plugin, then verify actual headless runs.
- **Other findings (BA02–15/P2):** oversized Drive transfer retry policy; unbounded generation/abandoned-job retention; relink binary leaks; pending-share expiration; UI-isolate crypto; uncancelled library/reader search; extraction concurrency outside the queue; lost start-time snooze; reboot resetting backup cadence; stale delayed class alerts; blocked-channel false test success; missing topic OAuth scope; missing worker deadline/checkpoint. These remain findings, not repaired behavior.
- **Verification:** analyzer 0 issues; full Flutter suite 268/268 passed; native unit suite 15/15 passed with observed Gradle success; OSV no reported advisories across 114 hosted Pub dependencies. Logs/reports under `build/`. Native/transitive binary advisory coverage, real OAuth and physical-device battery/release profiling remain unverified.
- **Android evidence/screen inventory:** existing API35 emulator with target36 debug app, empty library and notification permission denied; no running app services. Brief Home sampling settled from 10.2% to 0.0% CPU; PSS 368,415 KiB and RSS about464–465 MiB are snapshots, not a leak/battery benchmark. Current empty dark Library captured and inspected at `screenshots/backend-audit-current-2026-10-24.png`; foreground restored. No deployment, fixture writes, permission changes, reboot or destructive integration run. UI unchanged and 0 visible strings removed; narrow/text-scale UI gates not applicable. Existing owner changes and Fresh REF preserved.

**Session 49 — PDF reader fixes and direct page entry (2026-10-24):** Implemented the nine review findings, with the user's correction that page numbers must be typed directly in the reading toolbar. Full repair record: [PDF_READER_REPAIR_2026-10-24.md](docs/audits/PDF_READER_REPAIR_2026-10-24.md).

- **Reader:** previous/next, direct numeric page input with keyboard Go and inline validation, fit, and immediate bookmark state. Search occupies the header with separate match navigation; the lazy page/bookmark browser and layout choice live in More. Toolbar splits for enlarged text, browser filters wrap, and PDF/thumbnail shadows plus redundant loading/error surfaces are removed. Stable PDF constraints prevent chrome/keyboard changes from resizing the document during interaction; viewport movement cancels competing navigation/inertia.
- **Backend:** extraction follows file identity/hash/generation instead of metadata revision. A retained document reference protects unlocked extraction after closing the viewer. Search combines native occurrences and OCR-only pages, uses debounced/cancellable phrase queries, and refreshes indexing results without moving the reading position or swallowing a newly typed query. Bookmark writes are serialized against current settings.
- **Verification:** analyzer 0 issues; full tests 268/268 passed; normal debug APK built. Native harness on `emulator-5554` passed direct typing, stable viewport, bookmark/browser, mixed OCR/native search, indexing refresh races, drag, snap, reversal, double-tap zoom, fit and zoomed pan. Independent source review found no remaining must-fix in the reviewed concurrency/lifecycle/viewport paths. Native light/dark, 320 dp / 1.3× and 2×, numeric keyboard and page-browser captures were inspected; responsive QA uses a normal app binding because the test binding retained stale dimensions after resizing. See repair report for exact evidence and limits.
- **Copy:** 9 redundant text roles removed (generated repetitions counted once). Password privacy, validation/recovery errors, changing status and accessibility labels remain for safety/usability. No schema/package/platform changes; owner edits and `Fresh REF` preserved. Physical-device FPS, large scanned-document stress and normal-speed recording review remain unverified.
- **Closeout:** final analyzer 0 issues; post-adjustment toolbar/regression checks 12/12 passed. Final normal APK installed; pre-test app data restored and isolated preview data removed. `screenshots/pdf-reader-final-restored.png` confirms the original empty dark Library. Display restored to 1080×2400 / 420 dpi / 1.0× and original dark system mode.

**Session 48 — PDF reader UI/UX and backend review (2026-10-24):** Reviewed the current reader, PDF/search engine, SQLite progress/settings, indexing/extraction and document lifecycle, with an independent source review. Full findings and repair contract: [PDF_READER_REVIEW_2026-10-24.md](docs/audits/PDF_READER_REVIEW_2026-10-24.md). No production source, dependency, schema or platform configuration changed; existing owner edits were preserved.

- **Confirmed root causes:** a favorite/metadata edit changes the revision checked by an active extraction job; cancellation is swallowed without requeueing, stranding the material at `indexing`. `tool/audits/pdf_reader_backend_probe_test.dart` reproduces this with real SQLite and a blocked fake extractor. Reader bookmark writes emit settings changes but the reader ignores them, leaving controls stale. Native matches take priority over indexed OCR matches; search queries use inconsistent semantics and retain stale results. Background indexing borrows a viewer document without retaining its lifetime. Gesture-start chrome hiding resizes PDF constraints while custom springs and native navigation can compete for the viewport matrix.
- **Device evidence:** `tool/audits/pdf_reader_review.dart` and its driver completed on `emulator-5554` (exit 0). Viewport height changed from 656.8 dp to 914.3 dp when controls hid. Bookmark storage was `[1]` while its button still said `Bookmark page 1`. Six inspected captures in `screenshots/pdf-reader-review/` cover the 411 dp light reader, visible/hidden chrome, search, bookmark tap, native match highlight and search closed with active results. Header truncation, mixed search/bookmark controls, clipped search-field visibility within the fixed tools panel and the pronounced page shadow are recorded defects.
- **Verification:** `flutter analyze` 0 issues; full existing `flutter test` 262/262 passed; backend observational reproduction 1/1 passed and reran successfully; final analyzer 0 issues and audit-source formatting passed. The observational probes document current defects, not fixed behavior. Narrow 320 dp / 1.3× and 2× captures were inspected but are unreliable after integration image-surface conversion cropped retained content; responsive/keyboard, dark reader, large scanned PDF, normal-speed motion and physical-device profiling remain unverified. Display overrides were restored to 1080×2400 / 420 dpi / 1.0×. Original app APK was reinstalled successfully; relaunch encountered a SQLite startup lock and onboarding, with Skip used toward the prior empty Library. Startup recovery is not certified by the PDF tests; no app-data-clear command was used. Visible strings removed: 0; safety copy and `Fresh REF` retained.
- **Final emulator state:** inspected `screenshots/pdf-review-restored.png`; original app returned to the empty dark Library matching the initial screenshot. The startup lock was transient; no underlying storage fix is claimed.

**Session 47 — Note editor overhaul and toolbar verification (2026-10-23):** Completed the approved note-editor rebuild and verified it on-device. No schema, dependency or platform configuration changed.

- **One editing surface:** the dock now exposes Style, Highlight, Checklist and Images; tapping note or checklist text enters editing. The app bar carries the note title with a small unsaved-dot instead of a stored-on-phone line.
- **Formatting:** `note_toolbar.dart` now uses a two-row bar: Bold, Underline, Heading, Body, Bullets, Numbers and Checklist, followed by Clear, Undo and Redo. It distributes seven controls evenly, uses `FittedBox` to prevent glyph clipping, and preserves semantic labels at 320 dp and 2× text. The dock wraps to two rows at 320 dp / 2× text without clipping.
- **Drafts and empty notes:** Back preserves a draft and leaves; an explicit discard remains available. Title-only and image-only notes are valid; the UI uses `Untitled note` when the title is blank. `LibraryStore.saveNote` and backup restore now allow an empty body while enforcing the 20,000-character limit.
- **Attachments and typing:** image actions (open, save, remove) live in the image menu; removing an attachment updates the note immediately. Word count is debounced by 220 ms while typing. Selection color, caret and handles use the shared theme; unchecked checklist contrast was raised.
- **Tests:** added controller/span coverage, a 320 dp / 2× format-bar layout test, title-only saving, and updated note-back, subject-picker, visual and regression expectations. The attachment regression now verifies the Image actions flow. `flutter analyze` reports **no issues**; full `flutter test` passes **245/245**.
- **Visual QA:** `emulator-5554` at 1080×2400 / 420 dpi and 320 dp / 2× text. Verified the dark note view, inline format bar above the keyboard, active Heading state, checklist toggle and strikethrough, draft restoration, and 2× dock wrapping. Display density and font scale were restored to 420 dpi / 1.0, and the app returned to the library. Generated previews include `note-format.png`, `note-checklist.png` and `note-dark.png`; the stale `note-format-sheet.png` was removed and the `Fresh REF` reference set was restored intact.

**Session 45 — Copy-discipline remediation, batches A–B (2026-10-23):** Applied the approved audit to the core surfaces and forms. No schema, dependency or platform configuration changed.

- **One heading per page:** removed duplicate app-bar titles from Settings sub-pages, All subjects, timetable and timetable import, backup/restore and the subject editor. Subject editor now top-aligns instead of vertically centring a short form.
- **Library and lists:** removed taglines and secondary labels from add sheets, empty states, favorites, All subjects, continue card and subject header. Settings rows now carry the current value on the trailing edge with a 1.4× text-scale stack; storage card shows values only, no explanatory sentences.
- **Forms:** removed `(optional)` suffixes, `e.g.` placeholder prose and redundant helper lines from subject, import, exam, timetable, reader and note forms. Optional fields remain behind "More details"; bell-schedule guidance is one line. Notes body hint removed.
- **Backup and privacy:** backup screen is titled "Local backup." with one-sentence status; CTA now sits in an opaque docked bar with a hairline separator and 128 px list tail, so scrolling content no longer paints under it. Restore states are named ("Passphrase needed.", "Restore failed.", "Restore complete."). Privacy page keeps only the safety bullets; its four decorative action rows were removed.
- **Tests updated:** `exam_sheet_layout_test.dart` now expects the `Subject` label; earlier copy expectations in interaction, library-state and motion tests were updated with the source change.
- **Verification:** `flutter analyze --no-pub` 0 issues; `flutter test --no-pub` 237/237 passed. On `emulator-5554`: new subject at 1.0× and 2.0×, backup at 1.0×, 2.0× and after the dock fix (`screenshots/batch-b-subject-form.png`, `-fixed.png`, `-2x.png`, `batch-b-backup-top.png`, `-2x.png`, `-final.png`), privacy (`batch-b-privacy.png`) and timetable import (`batch-b-timetable.png`). Font scale restored to 1.0 and app returned to Library. Remaining classroom and reader copy is still under audit.

**Session 46 — Classroom copy closeout and onboarding frame (2026-10-23):** Finished the approved copy audit and rebuilt the onboarding layout around one stable frame. No schema or dependency changes.

- **Classroom:** the welcome now says "Connect your account." with one line about offline files; empty, up-to-date, review, activity, account, switch/disconnect and removed-files states use short status copy. "New version available. Current copy kept." and "Already saved" replace trailing explanations. Removed the helper subtitle from the destination row and the suggested-class list; the approve-courses line is now "Nothing downloads until you approve files."
- **Onboarding:** every step shares one header row with the progress segments and a top-right Skip. Skip on the final step completes setup without creating the selected starters. The two illustrated steps now centre the illustration, headline, body and primary button as one block, so the artwork and CTA keep the same vertical position at normal text scale; the final setup step uses the same header and CTA zone, with its form filling the remaining space and scrolling only at extreme text sizes.
- **Copy removed:** duplicate bottom "Not now" and "Set up later" actions (Skip now owns that role), the About page's "Your files stay on this phone" subtitle, and the destination-row helper. `gcr_journey_test.dart` now expects the new version notice.
- **Verification:** `flutter analyze --no-pub` 0 issues; `flutter test --no-pub` 237/237 passed. Visual QA on `emulator-5554` at 1080×2400 / 1.0× for all three steps (`screenshots/onboarding-layout-1.png`, `-2.png`, `-3.png`), at 2.0× (`onboarding-layout-1-2x.png`, `-2-2x.png`, `-3-2x.png`) and at 320 dp / 2.0× (`onboarding-layout-1-320-2x.png`, `-2-320-2x.png`, `-3-320-2x.png`). Artwork, headline and CTA align across the first two steps; no clipping or overflow was found, and the final form scrolls rather than clipping at 320 dp / 2.0×. Font scale, display size and app state were restored to 1.0, 1080×2400 and Library. `flutter test` regenerated `docs/studli-previews` including `onboarding.png`.

**Session 40 — Button feedback and touch-target pass (2026-10-22):** Unified the press language across the app. `PressScale` now accepts a per-button `scale`/`enabled` override and a static pointer-claim set so only the deepest pressable animates (no parent-row flinch, no double haptic). `AppIconButton` gained hover/focus discs, a 2px keyboard-focus ring, `FocusableActionDetector` activation, and retains its 48×48 target; its delete icon now honors `size`. Button themes zero out elevation, use `Motion.fast`, and add state-aware focus rings; a single `ChipThemeData` makes selected chips ink-on-paper (radius 12) instead of the orange `secondaryContainer` fallback, with a matching checkmark. Reduced motion (`disableAnimations` or `motion == reduced`) now also selects `NoSplash`, while the default splash is `InkRipple`. Added `Sketch.clock`/`AppIcons.clock` with `assets/icons/clock.svg`; exam date/time controls use the sketch calendar/clock, and the exam delete control is an `AppIconButton`. Enlarged targets: continue-card dismiss and search-result actions to 48, note attachment/typography controls to 44, day presets and AM/PM/duration controls to at least 44; snackbar actions remain the documented exception because they cannot be wrapped. Wrapped the remaining bare buttons across classroom sync, exam sheet, settings, import, image viewer, note editor, timetable, search and library shell. **Root cause of the first failing suite:** the new `Center` inside `AppIconButton` expanded to bounded constraints, so `ListTile.trailing` consumed the whole tile and `TextField` prefix icons swallowed the input. Restoring the 48×48 `SizedBox` around `Center` fixed all seven failures. Verification: `flutter analyze` 0 issues; `flutter test` 237/237 passed; visual QA on `emulator-5554` in light and dark (home, subject rows, timetable, class editor chips, note editor dock, exam sheet, error screen) with the AppIconButton/list-row regression confirmed fixed. One emulator run hit a transient `SQLITE_BUSY` on `storage-coordinator.db` after a force-stop; recovered after stopping the leftover GCR test process and relaunching, unrelated to app code. Appearance and system night mode were restored to light after QA.

**Session 39 — GCR review and approval proposal (2026-10-22):** Completed a current-source review of all ten Classroom feature files, installed native Google sign-in/WorkManager paths, frontend entry points, shared import/copy/delete/storage/backup boundaries and tests. Recorded 32 findings in [GCR_REVIEW_2026-10-22.md](docs/audits/GCR_REVIEW_2026-10-22.md) and a concrete replacement flow in [GCR_REDESIGN_PROPOSAL_2026-10-22.md](docs/audits/GCR_REDESIGN_PROPOSAL_2026-10-22.md). Key root causes: Activity-dependent authentication in a headless Android worker; Google editor source size incorrectly compared with exported PDF size; peak disk staging/copies omitted from free-space estimates; noninterruptible network waits; missing preview/recovery/version actions and conflicting presentation state. Independent backend review corroborated the principal findings. No app implementation, schema, dependencies or Android configuration changed; redesign/fixes await owner approval.

**GCR review evidence/inventory:** `flutter analyze` 0 issues; existing full `flutter test` suite 198/198 passed. Added `tool/audits/gcr_review_probe_test.dart`: 12/12 explicitly observational host probes reproduce current defects, including a 117 px RenderFlex overflow at 320×740 / 2× text. These probes document broken behavior rather than certify it or act as desired-behavior regression tests. Reviewed UI inventory: connect sheet, disconnected/reconnect/no-course states, active/archived cards, mapping/reset/disconnect sheets, global status, Sync details, subject action and onboarding/Settings entry points. Baseline capture skipped at owner's request; no screenshots/emulator installs/live OAuth actions were performed and no GCR pixel/motion or unattended background certification is claimed. Existing reference files and unrelated changes were preserved. Proposed migration must preserve material IDs/bookmarks/exclusions, retain independent subject bytes initially and mark unresolved legacy ownership/source history honestly.

**Session 38 (2026-10-22):** The Add exam sheet no longer overflows when a long subject is linked, and its fields are readable in dark mode. The subject dropdown now expands to its field and every item is single-line with ellipsis; the sheet surface, field fills, title, error and primary action use theme tokens instead of hardcoded paper/ink values, preserving the light paper rendering. Regression: `test/exam_sheet_layout_test.dart`. `flutter analyze` 0 issues; all 198 tests pass; visual QA on `emulator-5554` in light and dark.
**Historical status before the full-audit remediation:** The following session summaries are retained as history, not current release certification.
**Status:** Audit batch 3 shipped (Session 37): 15 more `audit.md` items closed - U3, C2, V7, X5, L7 (the encryption half), AX3, L8, L9, M5, U4, IM2, NB2, CS4, C3 and C6. There is one empty state now, and it says whether nothing has arrived yet or a search hid everything, with the button that puts it back; one rule for the tabs, so tapping the tab you are on goes up everywhere; a room reads as a place ("Room D-1") and today sits on a raised sheet in the schedule; the Library header carries a dismissible **Continue · title · page 12 of 40** row; a backup can be sealed with a passphrase in a new AES-256-GCM container while the plain archive stays the default; the muted tone clears AA on raised containers in light mode; the storage card names both of its scopes; a deleted material leaves no search rows behind; sheets and dialogs are lifted and scrimmed in dark mode; the note editor has four tools and one way into the text, with the keyboard put away by name; the search marker is measured on the paragraph that draws the words, so a match can no longer lose its last character; the nav destinations have stable keys and the accessibility integration test sets up its own preconditions; Drive's refusals are named and actionable; and the page-title rule is written down. `flutter analyze` 0 issues; all 131 tests pass; verified on `emulator-5554` in dark mode. Previous: audit batch 2 (Session 36): 22 items closed - U1, C4, L3, X7, V6, U2, C1, X1, M6, X3, L6, V5, L7 (warning half), BK1, AX2, TR1, CS1, CS2, CS3, L5, C5 and V9. Previous: audit batch 1 (Session 35): 13 items closed - M1, V1, V2, V3, V4, L4, L1, L2, H3, M2, M3, M4 and TR2. `flutter analyze` 0 issues; all 88 tests pass; verified on `emulator-5554` in light and dark. Previous: former deferred artwork complete (Session 34). Screen 21 now renders a fixed-color wax-seal vector with a reduced-motion-aware 460 ms stamp-in, and the defer rule has been removed from every active instruction file. Screen 4 art and the Screen 15 tea cup were already implemented under their current asset/widget names and were re-verified on-device. Previous: navigation lens pass complete (Session 32). The nav bar's inner selection capsule is now pixel-aligned to its icon (one shared cell grid for icons, painted lens and tap bins), drawn as an Apple **continuous superellipse** (`ui.RSuperellipse`) instead of a pure stadium, and morphed by a speed-chasing spring (leading "drop" bias, volume squash, edge-clamped so it never clips). On press the lens stays put (pressed icon sinks, lens swells in place) and glides to the new tab only on release; the drag gate is a custom 6 px horizontal-intent test with per-tab haptic ticks, and the outer press cushion is subtler. Outer frosted capsule/clipper unchanged. Prior session: end-to-end motion smoothness - removed the `ContainerRoute` peephole transition, routed every push through the platform fade-forwards transition with a transparent fallback, rebuilt the cold launch (instant `runApp`, no full-screen launch `Opacity`, instant header monogram), deferred the PDF engine until the reader arrival finishes, and fixed the double checkbox haptic.
**Verified target:** Flutter Android, min API 26 / compile-target API 36. iOS/Desktop are not certified by this session.
**Package ID:** `app.studylibrary.study_library`  
**Location:** `D:\APP`

---

## 1. Executive Summary & Design Vision

Studli is an uncompromising, offline-first personal study library built for PDFs, high-resolution study imagery, and notes. 

### Benchmark Standards
We reject sterile, corporate Google Material 3 dogma. All interactions, motion curves, and visual surfaces adhere to the highest echelon of mobile software craft:
- **Apple Fluid Interfaces (Chan Karunamuni, Marcos Alonso, Nathan de Vries):** Real-time finger tracking, interruptible springs, momentum conservation, zero latency.
- **Cultured Code (Things 3):** Delightful micro-spring bounces, tactile ink-fill squircle checklists, crisp typography, and quiet elegance.
- **Linear Mobile (Karri Saarinen, Tuomas Artman):** High-density craft, instant response times, pristine dark/light surfaces, perfectly balanced contrast.
- **Panic (Playdate / Analog Delight):** Tactile analog warmth, organic hand-drawn details, delightful physical feedback.

---

## 2. Codebase Architecture & File Map

```
lib/
├── main.dart                      # Instant cold launch, database bootstrap, runtime error boundaries
├── core/
│   ├── models.dart                # Pure immutable domain entities (Subject, MaterialItem, NoteDraft)
│   ├── library_store.dart         # SQLite persistence, transaction guarantees, full-text index
│   ├── app_failure.dart           # The named failure taxonomy and its one visual style
│   ├── backup_crypto.dart         # Optional passphrase container for backup archives (AES-256-GCM)
│   └── search_indexer.dart        # Offline background indexing & diacritic/typo tolerance
├── features/classroom_sync/        # Optional one-way Google Classroom download subsystem
│   ├── classroom_controller.dart   # UI state, auth lifecycle, course linking and disconnect
│   ├── google_classroom_clients.dart # Paginated Classroom/Drive API adapters
│   ├── drive_failures.dart         # What Drive refused, named and actionable
│   ├── sync_engine.dart            # Pure diff, dedupe, retry and state-machine logic
│   ├── sync_repository.dart        # SQLite remote-item memory and tombstones
│   └── sync_service.dart           # Robust bounded-concurrency download/import engine
└── ui/
    ├── design.dart                # Scheme, typography, StudliNav, static StoryArt + tap doodles
    ├── motion.dart                # Spring simulations, PressScale, LivingInkCheckbox, haptic vocabulary
    ├── library_shell.dart         # Root shell, reorderable bookshelf, bottom-sheet lifecycle
    ├── book_shelf.dart            # Custom sliver reorderable book spine collection
    ├── subject_book.dart          # Organic hand-drawn book spine card with item count badge
    ├── continue_card.dart         # The Library's "Continue · title · page" row
    ├── note_editor.dart           # Markdown note editor, Things 3 checklists, floating tool dock
    ├── reader_page.dart           # Offline PDF reader with fit-to-width canvas & bookmarking
    ├── image_viewer.dart          # Interruptible double-tap zoom & spring dismiss image viewer
    ├── search_page.dart           # High-speed local search with filter chips and real-time query
    ├── settings_page.dart         # System preferences, appearance modal, storage breakdown
    ├── backup_pages.dart          # Local JSON backup export/import & validation
    ├── onboarding.dart            # First-run tactile introduction & feature walkthrough
    └── opening.dart               # Vector monogram stroke reveal (HeaderMonogram)
```

---

## 3. Session Changelog & Audit History

### Session 1: Comprehensive System Audit & Prototype Deconstruction
- **Findings:**
  - Artificial startup delay of 1,050ms in `_OpeningHost` penalized every launch.
  - Sub-pixel animation math (0.18px line boil, 0.08 rad rotation) drained GPU without visual payoff.
  - Leaky 143ms periodic `Timer` running continuously while idle (`ambient_motion.dart`).
  - Fragile modal sheet layering where floating navigation pill collided with "Apply" and "Delete" buttons.

### Session 2: Core Engineering & Motion System Overhaul
- **Startup:** Eliminated the 1,050ms splash delay; boot sequence loads database immediately into UI.
- **Physics Springs:** Switched all transitions to mass `1`, stiffness `380`, damping `.78` natural springs.
- **Ambient Motion:** Replaced continuous timer with quantized frame controllers that sleep when offscreen.
- **Container Morph Transitions:** Replaced generic sliding routes with smooth `ContainerRoute` zooms.
- **Haptic Dispatch:** Implemented typed physical haptic feedback (`selection`, `light`, `medium`, `heavy`).

### Session 3: Visual Polish & Precision Regressions Pass
- **Navigation Pill (Dock & Lens):**
  - Eliminated the 6×6 circular black dot hardcoded inside the active tab item.
  - Replaced the murky yellowish tint (`0xfff6f3ed` / `0xfff3f2ed`) with clean frosted porcelain white (`alpha: .92`) matching the paper canvas (`#fffefc`).
  - Fixed scroll collapse bug in `flutter_mobile_nav_pill.dart`: dock remains full, stable, and floating at all times without collapsing into an awkward solitary icon.
- **Bookshelf Book Spines:**
  - Fixed item count alignment (`right: 42`, vertically centered, title right padding to `78dp`) to eliminate collisions with the right spine decorative bracket.
  - Fixed dirty rectangular color overflow: removed static `alpha: .08` resting box shadow from `PressScale(lift: true)` in `motion.dart`. Book spines now sit seamlessly on the paper canvas.
- **Note Checklist (Screen 11b):**
  - Upgraded `LivingInkCheckbox` with Things 3 / Apple Notes micro-spring scale bounce (1.0 → 0.84 → 1.15 → 1.0).
  - Designed tactile squircle ring with smooth animated ink fill and crisp white checkmark unfurl.
  - Refined "Aa Edit note text" affordance into a sleek rounded pill container.
  - Elevated the note editor floating toolbar with subtle drop shadow and clean border.
- **Quality Gates:** 
  - `flutter analyze`: **0 issues**.
  - `flutter test`: **23/23 tests passing**.
  - Verified on Android Emulator (`emulator-5554`) with updated screenshots.

### Session 4: Approved Illustration & Tea-Cup Integration
- **Tea cup:** Replaced the old stroked painter with a direct `studli-teacup-v2.html` port: pressure-ribbon pen engine, cached 3-frame line boil, three steam wisps, heart, ripple, cheers burst, sip level, happy/wired faces, rapid-tap caffeine state, haptics, reduced-motion static frame, `TickerMode` pausing, and bottom-center reaction pivot.
- **Shelf placement:** The cup is now a small Easter egg above the first subject book. Its contact shadow lands on the book's outer top border without covering the title/count or reserving the former oversized header row.
- **Subject empty states:** Added approved All/PDFs/Notes/Images SVGs and the exact per-tab copy. Art is centered at 172 dp with centered title/body and the existing Add material action.
- **Local backup:** Added the approved saved-state book/copy artwork at 150 dp, left aligned. The wax seal, filename, copy, and buttons remain untouched.
- **Theme mapping:** Added a `flutter_svg` color mapper for source ink/card/neutral colors; coral remains `#e5472b` and SVG opacity attributes are preserved in dark mode.
- **Root cause:** Previous screens reused generic story art and the old tea widget used stroked paths and a large standalone header slot; the approved sources now drive the dedicated surfaces directly.
- **Verification:** `flutter analyze` returned 0 issues; `flutter test` passed all 23 tests. `flutter build bundle --debug` includes all five new SVGs. Tea geometry was compared against the source HTML in Chrome and checked on `emulator-5554` in light/dark modes. Android APK assembly was blocked by the host JDK/Gradle loopback error (`Unable to establish loopback connection`), so new asset-key rendering still requires a fresh APK install when that host issue is cleared.

### Session 6: Optional Google Classroom One-Way Sync
- **Isolation:** Added a fully optional feature folder. Never-connected users retain the original library behavior and no periodic task is scheduled until a course is enabled.
- **Google APIs:** Integrated the current `google_sign_in` 7.2 authentication/authorization split, `googleapis` Classroom/Drive clients, full pagination, ACTIVE student courses, course work materials, classwork attachments, and announcements. Scopes live in one constant.
- **Persistence:** Migrated SQLite schema to v4 with `classroom_courses` and `remote_items`, including remote identity, source metadata, status, local document link, new flag, and permanent user-delete tombstones.
- **Sync engine:** Added pure-Dart diffing, local-content MD5 dedupe, v1 edit-ignore behavior, unsupported/unavailable reporting, exponential retry, a guarded state machine, cancellation, free-space checks, and three-worker bounded concurrency.
- **Downloads:** Streams Drive binaries to `.part`, checks size/MD5, atomically renames, and then calls the existing import pipeline. PDFs/images are preserved; Docs/Slides export to PDF. One-file failure does not stop the batch.
- **Scheduling:** WorkManager runs every six hours on unmetered network with battery/storage constraints. Silent-auth failure stores `needsReconnect` and avoids a retry loop.
- **UX:** Added optional onboarding, Settings connect/manage screens, course-to-subject mapping, first-sync count/size confirmation, sync details/retry, per-subject sync controls, new badges, reset memory, and keep-files disconnect.
- **Root-cause fixes:** Prevented computed `syncNew` fields from entering material SQL updates, made disconnect clear local links even when Google is unreachable, capped remote titles to the existing 80-character import contract, and added a release-only inert compatibility shim for Flutter's generated dev-plugin registration so normal future `pub get` runs cannot break release Java compilation.
- **Nav/tab regression:** Did not edit `flutter_mobile_nav_pill.dart`. Verified all four destinations, selected semantics, light porcelain/dark rendering, content overlap, and settled tab switching on `emulator-5554` after Gemini's navigation work.
- **Verification:** `flutter analyze --no-pub` returned 0 issues; all **29/29** unit/widget tests passed. Debug and release APKs built, installed, launched, and produced no fatal/ANR log entries. Release signing currently falls back to the Android debug certificate because `android/key.properties` is intentionally absent.
- **External verification pending:** A real Google account, OAuth consent configuration, Android/Web client IDs, Classroom corpus, background silent sign-in, restricted-scope approval, and Drive export-limit behavior require the owner's Google Cloud setup and device account.

### Session 7: Glass Navbar Integration & Production APK

**Root cause:** The old `flutter_mobile_nav_pill.dart` was a single-file custom widget with no physics engine, no per-device tier system, and limited animation fidelity. The new glass navbar (authored by Claude from the design spec) brings a full spring physics engine, hardware-tier detection, optional fragment shader refractive lens, and keyboard-float behavior.

**Changes made:**

- **Deleted:** `lib/ui/flutter_mobile_nav_pill.dart` (replaced entirely).
- **Added (lib/ui/):** `glass_nav_bar.dart`, `glass_surface.dart`, `glass_spring.dart`, `glass_lens_shader.dart`, `glass_quality.dart`.
- **Added:** `shaders/studli_glass_lens.frag` — GLSL fragment shader for refraction on full-tier devices.
- **`pubspec.yaml`:** Added `shaders:` section with `shaders/studli_glass_lens.frag`. `device_info_plus` was initially added but then removed (see below).
- **`lib/main.dart`:** Added `await GlassQuality.instance.init()` before `runApp`.
- **`lib/ui/design.dart`:** Rewrote `StudliNav` as a `StatefulWidget` owning `GlassNavController` (scroll-collapse), wired `scrubValue`/`scrubbing` pass-through for live 1:1 droplet finger-follow, added `_BadgeIcon` (spring-animated search notification dot), removed all old `MobileNavPill` references.
- **`lib/ui/library_shell.dart`:** `StudliNav` `Positioned.bottom` is now `MediaQuery.viewInsetsOf(context).bottom` — navbar floats above the software keyboard on every tab. Added `pageDraggingNotifier` (`ValueNotifier<bool>`) wired to `MotionPager.onDragging` for live scrub tracking.
- **`analysis_options.yaml`:** Added `newnavbar/**` to the `exclude` list (reference folder, not compiled).
- **`test/motion_test.dart`:** Removed stale `progress:` parameter from `StudliNav(...)` call.
- **`glass_nav_bar.dart` key fixes:**
  - Added `ValueKey('nav-$i')` to each `Semantics` widget so tests can locate nav items by key.
  - Added `import 'package:flutter/foundation.dart'` to resolve `ValueListenable`.
  - Fixed deprecated `Matrix4..scale()` → `..setEntry(0,0,sx)..setEntry(1,1,sy)`.
  - Added `// ignore: use_null_aware_elements` + kept safe `if (lens != null) lens,` form.
  - Added `// ignore: prefer_const_constructors_in_immutables` on the constructor.
  - Wrapped `<double>` / `<bool>` in backticks in doc comments to silence `unintended_html_in_doc_comment`.
- **`glass_quality.dart`:** Dropped `device_info_plus` entirely. On Windows, its Android `build.gradle` uses a Kotlin path resolver that breaks when the pub cache (`C:\`) is on a different drive than the project (`D:\`) under AGP 9. The runtime governor (`reportEpisode`) auto-demotes tier on two consecutive janky animation episodes — more accurate than a static startup probe anyway.

**Quality gates:**
- `flutter analyze` → **0 issues** ✅
- `flutter test` → **31/31 tests passing** ✅
- `flutter build apk --release --no-tree-shake-icons` → **`build/app/outputs/flutter-apk/app-release.apk` (111 MB)** ✅

**Keyboard behavior:** On the Search tab, the navbar stays fully visible above the IME at all times — no hiding, no overlap. Tab switches while the keyboard is open smoothly dismiss it (via `FocusManager.instance.primaryFocus?.unfocus()` in `_commit`).

**Deferred items unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal stamp — not touched.

---



## 4. Verified Screen Inventory (`screenshots/`)

All 38 key screens and states are captured in `D:\APP\screenshots\`:

| Screen ID | Filename | Description |
|:---|:---|:---|
| `00` | `00_brand_opening_ribbon.png` | App cold launch monogram reveal |
| `01` | `01_subject_notes_tab.png` | Subject detail: Notes filter tab |
| `02` | `02_subject_pdfs_tab.png` | Subject detail: PDFs filter tab |
| `03` | `03_subject_all_tab.png` | Subject detail: All materials view |
| `04` | `04_subject_images_tab.png` | Subject detail: Images tab (*empty art redraw deferred*) |
| `05` | `05_sort_and_filter_sheet.png` | Fluid bottom sheet for sort & filter options |
| `05b` | `05b_subject_sort_filter_sheet_full.png` | Full-height sheet state |
| `06` | `06_subject_overflow_sheet.png` | Subject action menu (Rename, Reorder, Delete) |
| `07` | `07_add_material_sheet.png` | Add material modal sheet |
| `08` | `08_material_row_actions.png` | Contextual material row actions |
| `09` | `09_search_with_query_and_results.png` | Real-time search with active query & chips |
| `10` | `10_search_clear_button_active.png` | Search clear button interaction |
| `11a` | `11a_note_editor_clean.png` | Note editor clean draft view |
| `11b` | `11b_note_editor_checked_strikethrough.png` | **Refined** Things 3 checklist with squircle ink check & strikethrough |
| `11c` | `11c_note_editor_unsaved_dialog.png` | Unsaved note changes alert dialog |
| `11` | `11_material_context_menu.png` | Long-press material context menu |
| `12` | `12_pdf_reader_canvas.png` | PDF reader continuous canvas |
| `13` | `13_pdf_reader_controls.png` | PDF reader overlay controls & page scrubber |
| `14` | `14_library_home_bookshelf.png` | **Refined** Home bookshelf: clean paper, item count positioned, frosted white nav pill |
| `15` | `visuals_library_teacup_final.png` | **Updated** compact animated tea cup seated on the first book edge; dark-mode verification |
| `16` | `16_add_subject_form_sheet.png` | Create / edit subject modal sheet |
| `17` | `17_favorites_tab_view.png` | **Refined** Favorites tab with clean frosted nav pill |
| `18` | `18_settings_tab_overview.png` | **Refined** Settings tab overview with clean frosted nav pill |
| `19` | `19_settings_storage_breakdown.png` | Storage breakdown & cache management |
| `20` | `20_backup_create_page.png` | Backup export configuration |
| `21` | `21_backup_wax_seal_verified.png` | Backup confirmation screen (*wax seal redraw deferred*) |
| `22` | `22_settings_scrolled_appearance.png` | **Refined** Scrolled settings: nav pill remains stable and floating |
| `23` | `23_appearance_theme_options.png` | Appearance theme picker dialog |
| `24` | `24_dark_mode_settings.png` | Dark mode settings view |
| `25` | `25_dark_mode_library_shelf.png` | Dark mode library bookshelf |
| `26` | `26_dark_mode_subject.png` | Dark mode subject detail |
| `27` | `27_dark_mode_note_editor.png` | Dark mode note editor with inverted ink checks |
| `29` | `29_appearance_picker_modal.png` | Theme selection sheet |
| `30` | `30_dark_mode_settings_page.png` | High-contrast dark mode settings |
| `31` | `31_dark_mode_library_bookshelf.png` | Dark mode book spine artwork |
| `32` | `32_dark_mode_subject_detail.png` | Dark mode material list |
| `33` | `33_dark_mode_note_editor_screen.png` | Dark mode typography & tool dock |
| `34` | `34_light_mode_restored.png` | Restored light mode paper verification |
| `35` | `35_library_ready.png` | Clean library state |
| `36` | `36_all_subjects_list_view.png` | Compact list view of all subjects |
| `37` | `37_about_studli_modal.png` | About Studli credits dialog |
| `38` | `38_search_active_results_biology.png` | Filtered search query results |
| `39` | `classroom_settings.png` | Settings integration and optional Classroom entry |
| `40` | `classroom_connect_sheet.png` | Privacy-first Google Classroom connect sheet |
| `41` | `classroom_missing_config.png` | Designed missing OAuth configuration state |
| `42` | `navpill_light_settings.png` | Light porcelain nav regression with Classroom entry |
| `43` | `navpill_search_light.png` | Search destination and active nav lens regression |
| `44` | `navpill_favorites_light.png` | Favorites destination and active nav lens regression |
| `45` | `release_apk_verified.png` | Installed release-mode APK on emulator |

### Session 37 captures (audit batch 3)

The table above is the historical inventory; the batch-3 evidence lives beside it in the same folder.

| Filename | Description |
|:---|:---|:---|
| `s37-library.png` | Library header with the schedule strip reading **Room D-1** |
| `s37-library2.png` | The **Continue · studli-scan… · page 3 of 6** row in the Library header |
| `s37-search2.png` | The search marker over `scannedquokka3`, trailing digit included (IM2) |
| `s37-fav3.png` | Favorites with nothing matching: the query, the reason and **Clear search** (U3) |
| `s37-fav4.png` | The same pane after the reset put every favorite back (U3) |
| `s37-note3.png` | The note editor's four tools and the **Hide keyboard** action (U4) |
| `s37-timetable.png` | The week with **Room D-1** and **Room Lab-2** (V7) |
| `s37-backup3.png` | The backup page with the passphrase switch on and its two fields (L7) |
| `s37-settings.png` | The storage card naming both scopes: library files and everything (L8) |
| `s37-sheet.png` | A lifted sheet with a readable scrim in dark mode (M5) |
| `s37-discard2.png` | The leave-note dialog, lifted off the page (M5) |

### Session 38 captures (exam sheet)

| Filename | Description |
|:---|:---|
| `exam-sheet-add-light.png` | Add exam sheet in light mode with the selected long-subject dropdown fitted |
| `exam-subject-menu-light.png` | Open subject menu; the long subject truncates with an ellipsis instead of widening the field |
| `exam-sheet-add-dark.png` | The same sheet in dark mode; theme-aware surface, fields and primary action |
| `exam-subject-menu-dark.png` | Dark-mode subject menu with readable rows and the long subject ellipsized |

---

### Session 5: Apple iOS Liquid Glass Physics & Universal Dynamic Hardware Calibration
- **Objectives & Architecture:**
  - Integrated `liquid_glass_widgets: ^1.12.0` across the entire application navigation and tool surface hierarchy.
  - Implemented dynamic runtime hardware calibration via `LiquidGlassWidgets.wrap(adaptiveQuality: true, ...)` in `lib/main.dart` to automatically calibrate shader samples and blur passes across 60Hz–120Hz Android devices (from Helio G99 / Mali-G57 to flagship chips).
  - Upgraded Primary Nav Dock (`lib/ui/flutter_mobile_nav_pill.dart`) to an `AdaptiveGlass` superellipse dock with organic velocity-coupled concave waist pinching (`pinch = stretch * 3.8`), specular upper rim reflection, and translucent porcelain fills.
  - Upgraded Note Editor Toolbar (`lib/ui/note_editor.dart`) to `GlassContainer` with `LiquidRoundedSuperellipse(borderRadius: 40)`.
  - Upgraded PDF Reader Scrubber Dock (`lib/ui/reader_page.dart`) to `GlassContainer` with `LiquidRoundedSuperellipse(borderRadius: 32)`.
  - Upgraded Subject Multi-Selection Bulk Action Pill (`lib/ui/library_shell.dart`) to `GlassContainer` with `LiquidRoundedSuperellipse(borderRadius: 32)`.
- **Quality Gates & Test Results:**
  - `flutter analyze`: 0 issues found.
  - `flutter test`: 23/23 tests passed (100% green).
  - Emulated Visual Verification (`emulator-5554`): Verified binary screenshots (`14_library_home_bookshelf.png`, `18_settings_tab_overview.png`, `01_subject_notes_tab.png`).
- **Production Deliverable:**
  - Release APK built successfully: `D:\APP\build\app\outputs\flutter-apk\app-release.apk` (108.1 MB).

---

## 5. Former Deferred Work

Approved references were supplied and integrated in Session 4 for the subject empty states, tea cup, and Local backup saved-state illustration. The existing small wax seal next to the filename was intentionally left unchanged, per the integration brief.

---

## 6. Developer & AI Agent Runbook

### Environment Variables (Windows)
```powershell
$env:JAVA_HOME = "D:\SDK\java\jdk-17.0.20.1+1"
$env:Path = "D:\SDK\flutter\bin;D:\SDK\java\jdk-17.0.20.1+1\bin;D:\SDK\android\platform-tools;$env:Path"
```

### Verification Commands
```powershell
# 1. Static Analysis (Must always return 0 issues)
flutter analyze

# 2. Automated Test Suite (currently 70 tests)
flutter test

# 3. Build & Install on Running Emulator
flutter build apk --debug
adb -s emulator-5554 install -r build\app\outputs\flutter-apk\app-debug.apk
adb -s emulator-5554 shell am start -S -n app.studylibrary.study_library/.MainActivity

# 4. Binary Screenshot Capture via ADB (DO NOT pipe stdout in PowerShell)
adb -s emulator-5554 shell screencap -p /sdcard/screen.png
adb -s emulator-5554 pull /sdcard/screen.png "D:\APP\screenshots\<screen_name>.png"
```

---

### Session 6: Google OAuth test configuration and configured APK

- Wired the owner-provided Web OAuth client ID at build time through the existing `STUDLI_GOOGLE_SERVER_CLIENT_ID` Dart define. No OAuth secret was added to source, generated configuration, or the APK build command.
- Verified the repository contains no `GOCSPX-` client-secret pattern.
- `flutter analyze --no-pub`: **0 issues**.
- `flutter test --no-pub`: **29/29 tests passed**.
- Built the configured release-mode APK successfully. The build required a task-local temporary directory because the default Windows Java temp location failed to establish Gradle's loopback connection.
- Installed the configured APK on `emulator-5554`, launched Settings, opened the Google Classroom connection sheet, and started the Google Play Services sign-in activity. This confirms the build-time client configuration is active.
- Captured `screenshots/46_configured_release_home.png`, `screenshots/47_classroom_connect_configured.png`, and `screenshots/48_classroom_google_auth_launch.png` for visual verification. The Studli screens have no clipping, layout regressions, or fatal/ANR log entries.
- Google sign-in could not complete on the QA emulator because its Google Play Services account flow reported no network connection. Real OAuth consent, course enumeration, Drive downloads/exports, and background authorization still require physical-device testing with the owner's listed university test account.
- This APK remains **debug-certificate signed** because no permanent `android/key.properties` release key is configured. It is appropriate for OAuth testing with the registered debug SHA-1, but it is not a Google Play production-signing deliverable.

---

### Session 7: Git Repository Initialization & GitHub Remote Push

- Initialized Git repository on branch `main`.
- Configured local repository author credentials (`Muhammad Waqas Ameer <waqasameer654@gmail.com>`).
- Created private remote repository `https://github.com/wolfie2007/studli.git` under GitHub account `wolfie2007`.
- Ignored and removed transient JVM heap dump artifact (`*.hprof`).
- Committed all project code, documentation, assets, tests, and screenshots.
- Pushed `main` branch to `origin/main`.
- Health check: `flutter analyze` passed with 0 issues; `flutter test` passed all 31 tests.

---

### Session 8: Custom SVG Icon System and Four-Tab Navigation Correction

- Added the explicit `AppIcons` enum-to-asset registry and reusable `AppIcon` / `AppIconButton` widgets in `lib/ui/app_icon.dart`, including fixed visual sizing, 48 dp semantic targets, reduced-motion support, favorite cross-fade/pop feedback, and the split delete-lid animation.
- Registered `assets/icons/` and migrated Studli UI icon call sites to the supplied single-colour SVG pack. Built-in PDF visibility, scroll-direction, zoom, and image-viewer chevron icons now use the pack.
- Retained the owner's original four navigation destinations (Library, Search, Favorites, Settings); the requested Add tab is intentionally absent. Corrected the light navigation capsule to the existing frosted porcelain surface with dark icons. Dark mode retains the charcoal capsule with warm-white icons.
- Root cause of the reported black light-mode nav: an earlier implementation followed the superseded near-black capsule instruction literally. The later owner correction takes precedence and the original light capsule styling is restored.
- Added asset-existence and sizing tests in `test/app_icon_test.dart`. Final health gate: `flutter analyze` reported 0 issues and `flutter test` passed all 31 tests.
- Debug APK built and installed successfully on `emulator-5554`. Verified the light Library/nav and dark Settings/nav captures, including the active Library/Settings cut-outs. Console scan found no `RenderFlex overflowed`, `overflowed by`, or `Unable to load asset` messages before the emulator disconnected.
- The exhaustive Section 8 screenshot matrix and debug-paint capture were not completed: `emulator-5554` disconnected during the automated matrix. Invalid external Google Settings captures were rejected rather than counted. Consequently, legacy `assets/studli/icon-*.svg` files were not deleted; deletion remains gated on completing that screenshot pass. `icon-open.svg` and `icon-restore.svg` remain required for the two explicitly unmapped legacy actions.

---

### Session 9: Google Classroom Client ID Baked Default & Debug Test APK

- **Root Cause:** In previous builds, `ClassroomConfig.serverClientId` defaulted to an empty string because it solely read from compile-time `String.fromEnvironment('STUDLI_GOOGLE_SERVER_CLIENT_ID')` without a default value. Building the APK normally (`flutter build apk`) resulted in `serverClientId.isEmpty`, which triggered an unhandled `FormatException` ("Google Classroom is not configured in this build...") when tapping "Connect Google Classroom".
- **Resolution:**
  - Configured the owner's registered Web OAuth Client ID (`914743521563-p63ov3lvj3rmkacshq7f94b43r4i4mh1.apps.googleusercontent.com`) as the `defaultValue` for `ClassroomConfig.serverClientId` in `lib/features/classroom_sync/classroom_config.dart`.
  - Compile-time `--dart-define` flag remains supported for optional overrides, but is no longer mandatory for APK builds.
  - No OAuth client secret was added or embedded in the codebase.
  - Refined error messaging in `lib/features/classroom_sync/google_classroom_clients.dart`.
- **Quality & Verification Gates:**
  - Static analysis: `flutter analyze` reported **0 issues**.
  - Automated tests: `flutter test` passed all **31/31 tests**.
  - Built debug test APK: `build\app\outputs\flutter-apk\app-debug.apk` (220.9 MB).
  - Built production release APK: `build\app\outputs\flutter-apk\app-release.apk` (111.2 MB) compiled cleanly with AOT optimization and tree-shaking.

---

### Session 10: Priority-1 UI/UX, Performance & Android Interaction Remediation

**Scope:** Priority-1 correctness and performance fixes only (from the recovered Antigravity session), followed by focused regression tests and on-device visual verification. All design (paper/charcoal palette, glass surfaces, custom motion) was preserved — no Material-3 substitution.

- **Scoped notifications (root cause):** `LibraryIndexer` progress ticks and page/open bookmark updates were calling `store.changed()`, which reloaded every mounted screen. Added `progressNotifier` + `notifyProgress([String? materialId])` in `lib/core/indexer.dart` (no longer broadcasts globally) and per-item `itemNotifier(id)` / `notifyItemChanged(id)` + `subjectsNotifier` in `lib/core/library_store.dart`. `changed()` now fans out to `subjectsNotifier`; `updateItem` takes a scoped early-return for page/opened-only edits and only broadcasts for real edits.
- **Refresh wiring:** `lib/ui/library_shell.dart` shelf/subject views listen to `subjectsNotifier` (+ `indexer.progressNotifier`); `lib/ui/reader_page.dart` listens only to `store.itemNotifier(item.id)` and its zoom readout moved into a `ListenableBuilder` (removed the per-frame repaint listener).
- **Rendering fixes:** `lib/ui/motion.dart` `ContainerRoute` backdrop collapsed to a single-pass `ColoredBox(withValues(alpha))` (was `Opacity` + `ColoredBox`); `lib/ui/motion_image_viewer.dart` replaced per-frame `setState` with a `displacementNotifier` + merged `AnimatedBuilder` and removed duplicate/feedback listeners; `lib/ui/tea_cup.dart` refactored to a `ChangeNotifier` painter model (`repaint:`) with lifecycle/offscreen/scroll pausing and `Motion.haptic` feedback.
- **Interaction correctness:** `lib/ui/search_page.dart` — `typed()` resets `exact = false` on a new query; the filter sheet's "Clear filters" now sets `subjectId = null`; the quadratic `results.hits.indexOf(hit)` lookup became an indexed loop. `lib/ui/note_editor.dart` caches the subjects future/attachment query and drives the word count through a `_wordCountNotifier` to avoid redundant dirty `setState`.
- **Regression tests:** Added `test/regression_test.dart` (5 tests) covering index-progress isolation, per-item notification routing (page/opened vs. real edit), search exact-mode reset, Clear-filters subject reset, and note-editor word count.
- **Quality gates:** `flutter analyze` → **0 issues**; `flutter test` → **36/36 passing**.
- **Visual verification:** Debug APK rebuilt and installed on `emulator-5554`; inspected Library, Search + filter sheet, Search results, Subject list, and the Note editor (word count `3 words`). No clipping, overflow, or layout regressions. Temporary screenshots were deleted after inspection to keep the repo clean.
- **Deferred items unchanged:** Screen 4 illustration, Screen 15 tea cup visual, Screen 21 wax seal — not touched.

---

### Session 11: Priority-2 Correctness, Gesture, Import & Quality Remediation

**Scope:** Priority-2 items (tab lifecycle, platform-adaptive scrolling, keyboard handling, haptics, batch-import performance, storage reporting) plus fixes for the Priority-1 notification-scoping regressions. All design (paper/charcoal palette, glass surfaces, custom motion, tea cup, bookshelf) preserved — no Material-3 substitution.

- **P1 regression fixed (root cause):** After Session 10, indexing no longer broadcast through `store`, so three screens that relied on the global notification to refresh during indexing went stale:
  - `lib/ui/settings_page.dart` `IndexProgressPage` now subscribes to `Listenable.merge([store, indexer.progressNotifier])` instead of the store alone.
  - `lib/ui/import_page.dart` now also listens to `indexer.progressNotifier`, so the post-import "Making text searchable · X of Y" progress advances.
- **§11 Storage reporting (root cause):** `_SettingsPageState` rendered a `TweenAnimationBuilder` → `LinearProgressIndicator` that always animated from 0 to 100% regardless of real usage, which read as a fake/misleading completion bar. Removed it; the card now shows only the real byte figure returned by `store.storageBytes()`.
- **§7A Platform-adaptive scrolling:** `lib/ui/library_shell.dart` `MaterialsList` no longer hard-codes iOS `BouncingScrollPhysics`; it uses `AlwaysScrollableScrollPhysics(parent: ScrollConfiguration.of(context).getScrollPhysics(context))` (Android clamps, iOS bounces). The custom cover-pull animation listens to `OverscrollNotification`, which both physics emit, so the affordance survives.
- **§8 Keyboard/result clearance:** `lib/ui/search_page.dart` replaced the fixed `SizedBox(height: 110)` list footer with `110 + MediaQuery.viewInsetsOf(context).bottom`, so with the shell's `resizeToAvoidBottomInset: false` the last search result still scrolls above the soft keyboard.
- **§9 Restrained haptics:** `TypeFilters` chip selection now uses the default subdued `HapticKind.selection` feedback instead of `HapticKind.light`.
- **§10 Batch import performance:**
  - `lib/ui/import_page.dart` duplicate inspection now reports progress ("Checking duplicates · X of N", determinate bar) and supports cancellation ("Continue without checking"), and each inspected file stores its computed SHA-256 on the entry.
  - `lib/core/library_store.dart` `importFile` accepts an optional `digest` so the caller's inspection hash is reused, eliminating the second full-file hash. The copied file is still re-hashed and verified, so integrity/tamper guarantees are unchanged.
- **§6 Tab lifecycle:** `SearchPage` defers its `loadRecent()`/pending-count queries until the tab is first shown (prewarmed inactive tabs no longer spend launch frames on them); `didUpdateWidget` loads them on activation.
- **§5 Indexing/search coalescing:** `SearchPage` listens to `indexer.progressNotifier` and only re-runs an active query after a 400 ms settle window, so background indexing never restarts search per file.
- **Regression tests:** Added a store test that a caller-supplied `digest` skips the pre-copy hash yet is re-verified against the tampered copy (`test/core_test.dart`), and a widget test that the materials list scroll physics follow the platform (`ClampingScrollPhysics` on Android, `BouncingScrollPhysics` on iOS) in `test/interaction_test.dart`.
- **Quality gates:** `flutter analyze` → **0 issues**; `flutter test` → **38/38 passing**.
- **Not changed / deferred:** reader route-transition consistency (§7B) and the Android Back/gesture matrix (§7C) were left as-is pending on-device validation; search/materials lists still build their children eagerly (§11 lazy-list conversion deferred as a higher-risk refactor). Deferred artwork (Screen 4, Screen 15, Screen 21) untouched.

---

### Session 12: Static Story Art, Touch Doodles & Live Theme-Switch Fix

**Scope:** Remove the hand-drawn entrance/line-boil/ink-trace animation from every illustration so all story art is static and instant, keep the tap-to-reveal doodles (fixed), and fix the theme switch that intermittently failed to apply while the app was running. Design language (paper/charcoal palette, glass surfaces, custom motion, tea cup, bookshelf) preserved.

- **Static illustrations (root cause):** `lib/ui/design.dart` `StoryArt` was a `StatelessWidget` that delegated to `GentleIllustration`, which gated a 0.18px line-boil and an ink-trace entrance behind `AmbientMotion.allowed`. Rewrote `StoryArt` as a lean `StatefulWidget` that renders only `SvgPicture.asset` (no boil, no trace, no periodic ticker). Deleted `lib/ui/illustration_motion.dart`, `lib/ui/ambient_motion.dart`, and `lib/ui/ink_trace.dart`; removed the `unawaited(AmbientMotion.initialize())` bootstrap call and its import in `lib/main.dart`. `lib/ui/onboarding.dart` now uses plain `StoryArt` (the parallax `AnimatedBuilder`/`DrawnStoryArt` wrapper was removed); onboarding text entrance (`StaggerIn`) and the swipe pager are intentionally retained.
- **Backup wax seal:** `lib/ui/backup_pages.dart` `_WaxSeal` is now a `const CustomPaint(size: Size(64,64), painter: _WaxSealPainter())` with `shouldRepaint => false` (no idle motion). Per policy the seal's artwork itself was not redrawn.
- **Touch doodles (fixed, not removed):** Only three drawings react to taps: About (`screen-01-0` → orange ribbon), Favorites empty (`screen-20-1` → sparkle pair), and the book empty state (`screen-18-1` → pencil scribble). Two defects were fixed: (a) the old code was gated behind `AmbientMotion.allowed`, so it was dead in battery-saver; it is now gated on `Motion.reduced(context)` only (shows nothing when the user reduces motion, per approved decision); (b) the hit target used default `Listener` hit-testing that only matched painted pixels — replaced with a `GestureDetector(behavior: HitTestBehavior.opaque)`. The `_DoodleReply` painter (scribble/ribbon/sparkles) moved into `design.dart`.
- **Theme switch simplified:** Removed the expanding-circle reveal (`_revealTheme` + `_ThemeRevealPainter`) from `lib/ui/settings_page.dart`; `choose` now awaits `save(value)` directly and the app theme changes with the standard `MaterialApp` crossfade.
- **Live theme-switch bug (real root cause):** `_StudyLibraryAppState` declared `late String theme = store.theme, motion = store.motion;` but `build` reads `store.theme`/`store.motion` directly — the `late` fields were only read inside `settingsChanged`. Because Dart `late` fields initialize lazily on first read, the first store notification (frequently the theme change itself) read `theme` for the first time *after* `store.theme` had already become the new value; the guard `theme != store.theme` was then always false and `setState` was skipped, so the running app never restyled (cold start worked because `build` reads the store directly). Fixed by initializing both fields eagerly in `initState`. This also explains the intermittent "sometimes the theme doesn't change" symptom.
- **Quality gates:** `flutter analyze` → **0 issues**; `flutter test` → **39/39 passing**. Debug APK rebuilt, installed, and launched on `emulator-5554`.
- **On-device verification:** Confirmed dark theme persists across cold start; Appearance live switch Dark→Light→Dark updates the whole running app instantly (status bar, surfaces, nav); Motion set to `System` (doodles require non-reduced motion); About illustration renders static and tapping it reveals the orange ribbon doodle. Deferred artwork (Screen 4, Screen 15, Screen 21) untouched.

---

### Session 13: Library Teacup Placement, Responsiveness & Reorder Animation Fix

**Scope:** Reposition/size the teacup on the first book of the main Library shelf so it visually rests on the book's top edge (side view), make it responsive, and fix the long-press reorder animation (cup flew with the dragged book). Cup artwork and its tap reactions were not touched (deferred Screen 15 item).

- **Root causes found:**
  - The cup `Positioned` lived inside the `SliverReorderableList` item subtree, so the drag proxy (a copy of the whole item child) carried the cup; the proxy also applied `Motion.reorderScale` (1.06) and 1.8° rotation to it, and the 44px in-item reserve poisoned the lift-shadow rect and rotation pivot for row 0.
  - The book SVG (`screen-09a-3.svg`, `BoxFit.contain`) is letterboxed inside the card box: the visible top line sits ~6px (short 64 card) / ~13px (long 78 card) below the `SubjectBook` render top, so pinning the cup shadow to the render top floated it above the visible line.
  - `onReorderEnd` fires at release, but `onReorderItem` (which applies the new order) is only called when the framework's 250ms drop-settle completes — fading the cup back in at release made it fade in on the still-flying proxy.
- **Placement fix (`lib/ui/library_shell.dart`):** `cupPlacement(...)` computes card metrics from the same formulas as `SubjectBook` (row width = min(view width, 840) − 48, card height 64/78 by name length), scales the cup box mildly with card width (`clamp(cardW/349, .88, 1.06)`), anchors `right` to the true card right edge, and derives `reserve` from the art letterbox pad (`artPad = (cardH − 62*artScale)/2 + 4.6*artScale`) so the cup base overlaps the visible top stroke (~planted contact tuned with `shadowDrop 5.5`). Cup box stays inside item bounds (`top: 4`) so the existing tap reactions remain hit-testable.
- **Reorder animation fix:**
  - `cupFade` `AnimationController` fades the cup out on lift of the first book (`onReorderStart`), restores it 250ms after release (after the drop-settle) for the stay-in-place case, and via `reorder()` once the new order applies for moves.
  - Dragging a non-first book up to slot 0 hides the old first book's cup at release (`cupFade.value = 0`) and fades it in on the new first when the order applies.
  - Added a 300ms "seat" glide (`seat` controller + `seatGlide` id set, `Transform.translate` per item) that settles the shifted rows from their drag positions into their new slots when the first book is dragged down, instead of the one-frame reserve hop predicted by the layout math.
  - `proxyDecorator` is index-aware: rotation/scale pivot and `BookLiftShadow(topInset: reserve)` target the card (not the reserve headroom); `lib/ui/book_shelf.dart` `BookLiftShadow` gained the optional `topInset`.
  - Pointer-cancel/lifecycle/size-change paths (`cancelDrag`) restore the cup immediately.
- **Quality gates:** `flutter analyze` → **0 issues**; `flutter test` → **38/38 passing** (previews regenerated via `visual_test.dart`). Debug APK rebuilt and installed on `emulator-5554`.
- **On-device verification:** Pixel-scanned screenshots confirmed cup base overlapping the card's top stroke in the normal layout; mid-drag captures show the cup gone with no cup in the proxy; release-without-move opens the local menu with the cup returning after the settle; drop swaps the order with the cup fading in on the new first book. Temporary probe tests and screenshots were deleted after inspection. Deferred artwork (Screen 4, Screen 15, Screen 21) untouched.

---

### Session 14: Tab-Switch Grey Wash (Dim Scrim) Removal

**Scope:** Remove the grey overlay the owner saw on the pages mid tab-switch — a tint "like a text-selection highlight" over the whole page, with the true paper color only visible in the thin seam between the two pages.

- **Root cause:** `_MotionPagerState.build` wrapped each page in a `Stack` with an `IgnorePointer(ColoredBox(Colors.black.withValues(alpha: Motion.departingDim * distance.abs())))` layer (`lib/ui/motion.dart`). At rest the selected page has `distance ≈ 0` (no dim) and the hidden page `≈ ±1` (dimmed, offstage), so the scrim was invisible — but during a switch **both** visible pages sit around `distance 0.3–0.7`, so both received a ~5–11% black wash. Because each page is also scaled to `1 - 0.06·|distance|` (`departingScale`), a seam opens between them; through that seam the undimmed `Scaffold` background (`paper = 0xfffffefc`) showed, which is why the owner perceived the undimmed color only "in between both."
- **Fix:** Removed the `IgnorePointer`/`ColoredBox` dim layer; the `Transform.scale` child is now `child!` directly. Pages keep their existing parallax + gentle scale depth cue but no longer change color during a transition. Deleted the now-unused `Motion.departingDim` constant (`.16`); `Motion.parallax` and `Motion.departingScale` remain in use. No other file changed.
- **Quality gates:** `flutter analyze` → **0 issues**; `flutter test` → **38/38 passing**. Debug APK built (`build\app\outputs\flutter-apk\app-debug.apk`).
- **On-device verification:** Not completed this session — `emulator-5554` disconnected during the matrix and the QA AVD did not come back online within the boot window. Static analysis, the full test suite, and the exact-diff review (only the intended scrim layer + one constant removed) passed; the change strictly deletes a translucent black overlay and cannot introduce a new color artifact. On-device confirmation of a settled and mid-swipe tab transition is still recommended when the emulator is available.
- **Deferred items unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — not touched.

---

### Session 15: MRP-1 Motion Refinement Pass (Phases 0–4)

**Scope:** Apply the owner-approved motion decision list (audit items #1–#41: 21 kept, 13 tuned, 3 rebuilt, 4 removed) across four phases, one commit per phase: `a6f6359` (tokens/haptics), `c0d50c9` (removals), `9e2d1e0` (tunes), `575e587` (rebuilds). No illustration/palette/layout changes, no new packages; every animation reads shared tokens and stays interruptible.

- **Phase 1 — tokens + haptics (`a6f6359`):**
  - `lib/ui/motion.dart` rebased shared durations (instant 100, fast 160, base 250, slow 300), chrome 200, added `navIn`/`navOut` (260/250), `containerIn`/`containerOut` (270/240), `badgeIn`/`badgeOut` (180/140) and semantic press/heart/ink/bookmark/chrome-travel tokens; deleted the four dead nav tokens and re-pointed every widget that hard-coded those values.
  - Added `MotionScope` (lite tier + haptics flags, inherited) and a semantic `Haptics` service (checkbox/pickUp/drop/favorite/error). All 34 call sites remapped; removed all decorative haptics (tabs, sheets, scrollers, viewer, etc.).
  - `PressScale` now uses a non-overshooting spring (`stiffness 700 / damping 56`), per-child scale (.96 buttons / .97 rows), no tilt, and skips its lift shadow in the lite tier.
  - Settings gained a "Haptics" toggle and a "Lighter effects" toggle (keys `haptics`, `motionTier`), both whitelisted and validated in `lib/core/backup_service.dart`.
- **Phase 2 — removals (`c0d50c9`):** deleted the title SharedElement hand-off (list→reader; container route kept), the per-row search cascade (`StaggerIn`/`FadeThrough` → single 100 ms first-appearance `FadeIn`), the pull-to-search gesture + stretchy subject heading (`PullReveal`, `pullProgress`, `coverPull`, `scroll()` handler), and swipe-row actions (`SwipeActions` + `rowExtent`/`fullSwipe`/`pullThreshold` tokens). The row ⋯ button and long-press selection remain as the affordances.
- **Phase 3 — tunes (`9e2d1e0`):** container route 320/280→270/240; pager departing shrink removed (parallax kept); nav slide 380/260→260/250 with glow params removed and `GlassQuality.standard` on lite/reduced; icon press .86→.92 non-overshooting; heart pop peaks at +22 %; ink checkbox total ~250 ms with 108 % bounce; NEW badge fade+scale .9→1 (no elastic); reader chrome single 200 ms slide+fade (40 ms stagger deleted); note photo single attachment plain fade; import progress smoothed at `Motion.fast`; tea cup — per owner decision only the performance part was done: steam/heart/burst now paint in their own `RepaintBoundary` layer (`_TeaEffectsPainter`) beneath the cup layer; wired mode, reactions and artwork untouched per the Screen 15 deferral.
- **Phase 4 — rebuilds (`575e587`):** `HighlightSweep` is now a stateless static marker (no ticker, no sweep; same wash/radius at rest); the three classroom sync `showDialog` AlertDialogs now run through the app's `studliDialog` route (stock pull-to-refresh kept). No stock `showDialog` remains in `lib/`.
- **Deviations reported:** tea cup reaction trim (#40) skipped by owner choice (Screen 15 deferral); `HighlightSweep` kept its marker-wash visual rather than switching to an underline; app-icon star crossfade (140 ms) and delete toy (440 ms) left literal — no token matches without changing their kept values. `PROJECT_STATE` Session 14 line 389 updated: `departingScale` is now removed too.
- **Quality gates (each phase):** `flutter analyze` → **0 issues**; `flutter test` → **38/38 passing**.
- **On-device verification (`emulator-5554`, cold-booted after an adb offline hang):** Library home shows the static "Search everything" entry, steam wisps animating over the cup, and a glow-free pill nav; search shows instant results with the static match marker and the pill floating above the keyboard; Settings shows the new Haptics (on) and Lighter effects (off) toggles; subject page heading is static at rest with ⋯ per-row buttons; a material opens through the container route into the reader with the static toolbar title. Motion smoothness itself cannot be judged from stills — a profile build on a low-end physical device remains recommended (checklist in the MRP report).
- **Deferred items unchanged:** Screen 4 illustration, Screen 15 tea cup (visual + reactions), Screen 21 wax seal — not touched.

---

### Session 16: Subject Book Opening — Clean Grow Rebuild

**Scope:** Owner asked to fix/upgrade the subject-book opening animation on the library shelf and to suggest a smoother feel. Owner-chosen direction: **A — clean grow**, no screen dimming, applied to the shared `ContainerRoute` (subject page, reader, import, note editor all open through it).

- **Diagnosis (code evidence, `lib/ui/motion.dart`):** `_ContainerTransform` stacked a black scrim (`ColoredBox`, up to 40% alpha), an animated `BoxShadow` (blur 16→0, alpha .14), and a full-screen `Opacity` over the entire destination page, driven by `Curves.easeOutCubic` across the whole 270 ms. The scrim dims the paper canvas (same artifact family as the Session 14 tab-switch dim the owner removed); the full-page `Opacity` forces a saveLayer over the whole destination every frame, and the destination's first build + raster (full-size `OverflowBox`) lands inside the transition window — the main jank suspect on 60 Hz low-end devices. `easeOutCubic` starts at instant max velocity (a "pop") while the press spring releases simultaneously; the inked book art never participates and is swapped instantly for a flat paper rect; `MotionScope.lite` ("Lighter effects") had no effect here, unlike `PressScale` (motion.dart:332).
- **Changes (`lib/ui/motion.dart` only; no call sites touched):**
  - Removed the black scrim and the full-page `Opacity`; the reveal is now a pure clip reveal through the opaque paper container (one composited layer fewer; no full-screen saveLayer over the settle).
  - Content is revealed by a short front-loaded ramp — fully solid once the container covers ~35% of the grow — so no ghost fragment at t=0 and no lingering fade over the settle.
  - Rect growth curve `easeOutCubic` → `Motion.emphasized` (zero start velocity: the page is picked up from the book, then settles); `containerIn`/`containerOut` 270/240 → 300/220.
  - Corner radius starts at `Motion.containerRadius` = 12 (matches the card's `BorderRadius.circular(12)`) instead of a hardcoded 14; shadow reduced (blur 16→10, alpha .14→.12, offset 6→4).
  - Destination page wrapped in `RepaintBoundary` inside the opacity so it rasterizes once and is composited per frame instead of repainting the whole page.
  - Lite tier degrades to a plain fade (no clip/shadow/container); reduced motion stays instant (unchanged); still fully interruptible for pops and Android predictive back (same route-driven animation).
- **Quality gates:** `flutter analyze` → **0 issues**; `flutter test` → **40/40 passing** (38 existing + 2 new regression tests in `test/motion_test.dart`: grows from source bounds → settles full screen → shrinks back on pop, asserts no black scrim layer; lite tier renders a plain fade with no container/clip).
- **On-device verification:** Not performed this session — the owner is verifying manually. Another agent is using `emulator-5554` for Classroom-sync (GCR) work in a separate session, so no adb/emulator commands were run from this session. Tuning knob if the owner wants a slightly different feel: `containerIn`/`containerOut` durations and the reveal ramp (`.35`).
- **Deferred items unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — not touched.

---

### Session 17: Google Classroom Background Sync — Shared-Database Close Crash Fix

**Scope:** Owner reported GCR sync failing on the university account (`@students.au.edu.pk`): after the background sync ran, every foreground library action threw `DatabaseException(database_closed 1)`. Fix the crash at its root, harden the worker, add the owner-approved school-account sign-in help text.

- **Root cause (proven on device + code):** `lib/features/classroom_sync/classroom_scheduler.dart` closed the shared sqflite database inside the WorkManager task (`await store?.db.close()` in a `finally` that ran on every pass, including early returns). sqflite defaults to `singleInstance: true` and `SqflitePlugin` keeps **static** database caches, so the background run (same app process; WorkManager job `systemjobscheduler:u10a29/1`, 91 ms at 22:14:14) closed database id 1 for the whole app — the foreground then threw `database_closed 1` (24 occurrences, logcat 22:14:14.363–22:16:36, killed `LibraryIndexer._run`). sqflite's own docs warn: with `singleInstance`, no background pass may close the database (`sqlite_api.dart:497`).
- **Changes:**
  - `lib/features/classroom_sync/classroom_scheduler.dart`: removed the close entirely — the database is process-shared and must never be closed from the worker; extracted a `@visibleForTesting runClassroomBackgroundSync` used by the dispatcher. Only a failed *silent sign-in* now flags `classroomNeedsReconnect`; other worker failures no longer demand re-auth.
  - `lib/core/library_store.dart`: `LibraryStore.open(background: true)` / `initialize(background: true)` — the background pass opens an existing library without running startup maintenance (materials reset, temp/stray-file cleanup, generation GC) and without creating a library when none exists.
  - `lib/ui/design.dart`: `readableError` maps `GoogleSignInException` codes (canceled / interrupted / uiUnavailable / userMismatch / config errors) to human copy, with fallback.
  - `lib/features/classroom_sync/classroom_sync_page.dart`: connect sheet gained the owner-approved "Using a school account?" help toggle (work-profile account visibility).
- **Regression test (`test/classroom_scheduler_test.dart`, new, 3 tests):** with a fake session, the pass keeps the shared database usable (real query round-trip afterwards) for silent-auth-null, silent-auth-throw, and unconnected cases; auth failures flag `classroomNeedsReconnect`, unconnected passes do not. Red-check: temporarily reinstating the historical `finally { db.close() }` fails all 3 with `DatabaseException(error database_closed)`; final code passes.
- **Quality gates:** `flutter analyze` on all touched files → **0 issues**; `flutter test` (classroom suites) → **9/9 passing**. The full-suite run this session was blocked by the other session's in-progress `lib/ui/nav_bar.dart` (`ValueListenable` missing import) and `lib/ui/library_shell.dart` edits — unrelated to these files.
- **On-device verification:** Defect evidence captured earlier via logcat on the owner's phone (`119652545F004287`); the phone left adb before the fix landed, so no post-fix device run this session — owner will build/install and confirm `database_closed` is gone.
- **Deferred items unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — not touched.

---

### Session 18: One Frost Recipe — Nav Rebuild, Overlay Reader Chrome, Glass Package Removal

**Scope:** Owner punch list: drop the `liquid_glass_widgets` refractive shader from the nav (it lagged and smeared over content on the phone), replace it with one consistent frosted recipe that reads premium without being cheap, fix the nav smudge over scrolling content and the old second-bar overlap on selection, and make the reader chrome an overlay that **reclaims space** and expands smoothly. No palette, illustration or layout-language changes.

- **New `lib/ui/nav_bar.dart` (single frosted surface used by every floating bar):**
  - `StudliFrost` — squircle path (1.28r span, .55d controls) + `ClipPath`, `BackdropFilter` σ20 over a paper-tinted fill (light `.72` / dark `.80`, lite `.96`), hairline lit rim (white `.60` / `.16`), outside soft shadow (α `.10` σ12 dy10 light / `.38` σ16 dark) with `dy: 10`; lite tier drops blur + shadow.
  - `StudliNav` — 64h capsule (side margin 20, max width 460, bottom gap 8) with an analytic `_NavSpring` (`Motion.smooth`); the indicator **follows the pager's `progress` as the single source of truth**, a horizontal drag scrubs the pager live through `onDragStart`/`onDragUpdate`/`onDragEnd` and release projects `round(pos + vIndex·Motion.projection)`; press squash (`navSurfacePressX/Y` .018/.075), velocity stretch (`|vIndex|·.05`, clamp `.18`), retap pulse, per-cell `Semantics(button, selected, label)`.
  - `StudliSelectionActions` + in-place morph: when a page reports an active selection the bar's content crossfades (AnimatedSwitcher, fade + slide) into a count chip + Move / Star / Delete — **no second bar**, so the old overlap is gone (the subject AppBar back already clears selection, so no Done button was added).
  - `StudliBottomFade` — 128px paper gradient behind the bar (`IgnorePointer`, opacity synced to nav visibility) so content dissolves under the bar instead of smudging through it.
- **Architecture / wiring:** `lib/ui/design.dart` now `export`s `nav_bar.dart` and the old inline nav was deleted; `lib/ui/library_shell.dart` reports chrome through a `_LibraryChrome {controller, selectionActive, actions}` registry (post-frame register on select-state change only), drives `pager` + `beginNavDrag`/`updateNavDrag`/`endNavDrag` (:428/:438/:442), adds the bottom fade, and the nav-visible condition is now `tab != 0 || libraryDockVisible`. `MaterialsList` owns the selection `ValueNotifier` + actions and reports them.
- **Reader is now a true overlay (`lib/ui/reader_page.dart`):** the `Scaffold` no longer uses the `appBar`/`bottomNavigationBar` slots (which reserved space forever, even with chrome hidden). Chrome moved into the body `Stack`: a top `AnimatedPadding` reserves `statusBar + toolbarHeight`, an `AnimatedPadding` bottom reserves the **measured** dock height (`dockKey` + `measureDock()`, re-measured on text-scale/rotation changes — never hardcoded), the top bar floats with a `_ReaderFade` melt gradient, and the dock is a `StudliFrost(radius: 32)` under `ReaderChrome`. Both paddings use `Motion.time(context, Motion.chrome)` (200 ms) with `Curves.fastEaseInToSlowEaseOut` — identical to `ReaderChrome` — so bars and page move as one; `accessibleNavigation` still forces chrome visible and the hidden-state ⋯ button moved to `8 + safe bottom`.
- **Glass package removed:** `lib/ui/note_editor.dart` toolbar (`StudliFrost(radius: 40)`, per-frame `Padding(viewInsets)`), `lib/ui/reader_page.dart` dock, `lib/main.dart` (`LiquidGlassWidgets.initialize/wrap` → plain `runApp`) and `pubspec.yaml` — `flutter pub get` reports `liquid_glass_widgets` is no longer depended on; `THIRD_PARTY_NOTICES` keeps the behaviour-reference acknowledgement.
- **Bugs found and fixed during the pass:**
  - A `Center` in the `bottomNavigationBar` slot expanded to full height (unconstrained) — every intrinsically-sized bar must self-size (`Center(heightFactor: 1)`); caught by the pager tests reporting `progress 0`.
  - Tap-to-cell mapping used `round()`, so tapping a cell centre landed in the next tab (Search opened Favorites) — now `floor()` bins `[i, i+1)`.
  - `StudliFrost` built its squircle paths from `LayoutBuilder.constraints.biggest`; in a loose-height slot (the new dock's `Positioned`) that is a phantom full-screen capsule, so the dock rendered **without its shadow or rim**. Paths are now derived from the painted `Size` inside the painters. Caught by pixel-scanning the regenerated preview: the nav showed its shadow band while the dock showed none.
- **Regression tests (+3):** `test/motion_test.dart` — nav-bar drag scrubs the shared pager, keeps the selection lock, and release commits the projected tab; `test/regression_test.dart` — reader chrome overlay (page clears the floating toolbar and the *measured* dock, expands mid-animation rather than jumping, and goes full-bleed `top 0 / bottom 844` when hidden, then restores); `test/visual_test.dart` — new `reader-image` / `reader-image-chrome-hidden` preview captures (generated page bitmap in a temp store).
- **Quality gates:** `flutter analyze` → **0 issues**; `flutter test` → **46/46 passing**.
- **Visual verification (previews, pixel-scanned):** `docs/studli-previews/favorites.png` nav is unchanged after the painter refactor — shadow above y758–771 (`#FEFEFC→#FAF9F7`), fill, indicator peak `#E0DFDD` at y803 (ink ≈ .11, matching the owner's `mrp1-home` measurement), shadow below y836–843. The reader dock now matches it exactly (shadow y758–771, frost fill `#FAF9F7`-over-white, content, shadow y828–843) and disappears completely (pure `#FFFEFC`) when the chrome hides, with only the ⋯ affordance at bottom-right.
- **On-device verification:** Not performed — `adb devices` is empty (the Classroom-sync session shares `emulator-5554`) and the owner elected to defer the device pass for now, rather than boot a second AVD. Evidence at this point: preview captures + 46/46 tests + 0 analyzer issues. Motion smoothness still cannot be judged from stills, so a device/profile pass remains the open follow-up.
- **Deferred items unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — not touched.

---

### Session 19: Search Field Root Fix, Cross-Tab Page Exchange, Pop Ramp

**Scope:** The owner's four approved items: fix the zero-width search-bar input, polish the Search tab, upgrade the cross-tab jump, and refine the container route's close. No palette/illustration changes; all motion still reads shared tokens and stays interruptible.

- **Search field bug — root cause (two layers):**
  - `SearchPage` and `AllSubjectsPage` used `prefixIcon: Center(child: AppIcon(AppIcons.search, size: 20))` with `prefixIconConstraints: BoxConstraints(minWidth: 40, minHeight: 40)`. A plain `Center` has no `widthFactor`, so it expanded to the constraint's max width; Flutter's `InputDecorator` then computes `inputWidth = max(0, maxWidth − accessoryInsets.horizontal)` → **0**, so the `TextField` had no room to paint anything (query text invisible, caret parked off-field).
  - Fixing the wrapper alone was not enough: `RenderConstrainedBox` applies `additionalConstraints.enforce(parent)`, so the slot's `minWidth 48` forced `AppIcon`'s 20px `SizedBox` up to 48×48 and `SvgPicture(fit: contain)` scaled the magnifier into a ~34px blob. Fixed by a shrink-wrapping wrapper — `Center(widthFactor: 1, heightFactor: 1, child: AppIcon(..., size: 20))` — inside the 48 slot, which keeps the glyph at its 20px design size.
  - Measured result on device and preview: field `x22..388`, icon ink `38..53` (20px glyph, **16px** inset from the border, vertically centred), hint/query text starting at `x75`. Only these two fields use a prefix icon (`SubjectSelector`'s `Find a subject` field has none); icon assets/sizing untouched.
- **Search tab polish (`lib/ui/search_page.dart`, `lib/ui/library_shell.dart`):**
  - Removed the auto-focus that opened the keyboard whenever the Search tab was selected (`select()`'s `value == 1` post-frame `focusSearch()` block). The keyboard now appears only on an explicit tap (the empty-state "edit search" affordance and the pushed subject-search route are unchanged).
  - The clear (✕) button now rebuilds from `ValueListenableBuilder<TextEditingValue>` on the controller so it appears/disappears on the same frame as the text; the `AnimatedOpacity` wrapper over the recents list (dead once the branch became `if/else`) was deleted.
  - A result's page-count query is memoized per card (`resolvePages()` in `initState`/`didUpdateWidget`, skipped entirely when `hit.pages.isEmpty`) instead of re-awaiting on every rebuild; per-page rows moved into `rows(context, data)` with a `typeLabel` getter.
  - Grow origin now comes from the tapped element: `openFrom(BuildContext source, [int? page])` measures the tapped row's `RenderBox` (page rows via `Builder`) instead of always growing from the card rect; `Rect.fromLTWH(24, 100, 300, 88)` remains the fallback.
- **Cross-tab jump = one page exchange (`lib/ui/motion.dart`, `lib/ui/library_shell.dart`):** `MotionPager` gained `int? jumpFrom`; the shell records the tab it is leaving (`jumpFrom = tab` in `select()`, cleared in `beginNavDrag()`). When a deliberate jump spans more than one tab from rest, the pager animates the leaving page out and the arriving page in — a single page exchange — while every tab in between is placed off stage, so no carousel sweep flashes past. Guards: the exchange is captured only when the gesture was at rest on the page it left (`(progress − old.selected).abs() < .02`), never while dragging or nav-scrubbing; a retap of the destination mid-flight keeps the pair (test-locked) and an interrupt to another tab re-bases to a clean adjacent slide.
- **Parallax `.025 → .06`:** the leaving page follows the finger at 94% instead of 97.5% (2.5% was imperceptible on a phone); the arriving page still travels the full width.
- **Pop ramp (`lib/ui/motion.dart`):** new tokens `containerReveal = .35` / `containerConceal = .12`; `_ContainerTransform` picks the conceal ramp while `animation.status == AnimationStatus.reverse`, so a pop keeps the page fully solid while the paper shrinks back and only fades through the last ~12% (≈26 ms) instead of showing an empty sheet for most of the close.
- **Regression tests (+5 → 51):** `test/regression_test.dart` — `search field layout / typed text keeps its width beside the leading icon` (asserts `EditableText` width > 50% of the field, input left > field left + 30, icon left < input left; red with the old code: `Expected: a value greater than <173.0> Actual: <0.0>`). `test/motion_test.dart` — a jump across tabs exchanges two pages and never sweeps the ones between (root 0/root 3 visible, root 1/root 2 absent, separation `.93–1.0` page); retapping a tab mid-jump keeps the exchange and does not snap; interrupting a jump lands on the tapped tab without a middle page; a reduced-motion jump lands on the target with no sweep; plus a pop assertion added to the existing container-route test (`opacity == 1` at 200 ms; red with a single ramp: `0.8917…`).
- **Quality gates:** `flutter analyze` → **0 issues**; `flutter test` → **51/51 passing**; previews regenerated (`docs/studli-previews/search.png`).
- **On-device verification (`emulator-5554`, debug APK rebuilt + installed):** `screenshots/qa-search-typed.png` — query `binary` visible with caret, 20px magnifier at the left, ✕ at the right, results under it with the keyboard up; `screenshots/qa-allsubjects.png` — the `Find a subject` field renders its hint (impossible with a zero-width input) beside the 20px glyph; `screenshots/qa-jump-live.png` — a Library→Settings 3-tab jump settling on the target with no intermediate page on screen. A true mid-flight still could not be captured: the pager spring (stiffness 380 / damping 28) settles in ~400 ms while an emulator `screencap` costs ~200–300 ms, so captures landed either side of the exchange; the exchange geometry is covered by the widget tests instead. Temporary probe tests and scratch captures were deleted.
- **Known limitation (deliberate):** interrupting an in-flight cross-tab jump with a *different* tab re-bases to the adjacent boundary instead of re-aiming the moving page (no cut, but the previously arriving page is replaced by the new destination's neighbour). Locked by the interrupt test; revisit only if the owner wants mid-flight re-aiming.
- **Deferred items unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — not touched.

---

### Session 20: Timetable Core (Phase 0) — Data Layer, Migration & Cleanup

**Scope:** Recover and finish the timetable feature's pure core after a prior session was lost to an auto-compaction loop (it rewrote the same three files repeatedly and never advanced). This session: fix the two inherited defects, add the SQLite v5 schema, and build the repository + tests. **No UI, no native notification work, and no changes to other agents' files** — the feature stays isolated in `lib/features/timetable/`.

- **Root cause of the lost session:** the agent looped on writing/re-reading `timetable_models.dart`; the on-disk leftovers were a stray `bool get duplicateKey => false;` placeholder and a one-line `if/else` in `_detectDelimiter` that produced two `curly_braces_in_flow_control_structures` infos. Verified the real repo (not the corrupted transcript): git clean, only `lib/features/timetable/` untracked.
- **Defects fixed:** removed the bogus `duplicateKey` getter (`timetable_models.dart`); braced the `if/else` in `_detectDelimiter` (`timetable_csv.dart`), clearing both analyzer infos.
- **Parsing engines verified/kept (already sound):** `parseTimetableCsv` (fence/BOM stripping, `,`/`;`/tab auto-detect, header aliases, quoted fields, day names/1–7, 12h & dotted & 4-digit times, combined `start-end` ranges, `all/odd/even` incl. A/B weeks, kind mapping, duplicate counting, per-line problems, 250-row cap, stops at trailing prose) and `aiTimetablePrompt` (header contract + optional bell schedule for period-number timetables).
- **Occurrence engine kept:** `timetableOccurrences` (term bounds + holiday breaks + odd/even parity from the term's week 1 + cancel/move overrides, day/start/title sort) with `next`/`current` helpers.
- **SQLite schema v4 → v5 (`lib/core/library_store.dart`):** new `_createTimetableTables` with `timetable_terms`, `timetable_classes` (`subjectId` → `ON DELETE SET NULL`, `termId` → `ON DELETE CASCADE`, index `timetable_class_term`), `timetable_overrides` (`UNIQUE(classId,day)`, cascade), and `timetable_breaks` (cascade). `version: 5`; `onCreate` and `onUpgrade` (`if (old < 5)`) both call it. Column names use `startMin`/`endMin` to avoid the SQL `END` keyword.
- **Notifier:** added `timetableNotifier` / `notifyTimetableChanged()`; `changed()` now fans out to it, mirroring `subjectsNotifier` (timetable classes reference subjects, so subject edits/deletes must refresh the timetable).
- **`lib/features/timetable/timetable_repository.dart` (new):** reads (`terms`, `activeTerm`, `classes`, `overrides`, `breaks`, `occurrences`); writes (`saveTerm`, `setActiveTerm`, `deleteTerm`, `saveClass`, `deleteClass`, `setOverride`, `clearOverride`, `addBreak`, `removeBreak`, `clearTimetable`, `importClasses`); reminder settings (`remindersEnabled`, `leadMinutes` 5/10/15/30/60 default 15, `startPing`, `pausedUntil`). All writes run under `store.lock`, commit in one transaction, and fire one `changed()`. `importClasses` replaces a term's classes, **auto-creates missing subjects**, and returns a `TimetableImportSummary`; stale-id updates and invalid rows throw `FormatException` instead of silently no-op'ing. No redundant `TimetableEntry` mirror was added — `TimetableDraftRow` (parse/import) and `TimetableClass` (persisted) already cover the two roles.
- **Regression tests (`test/timetable_test.dart`, new, 18 tests):** CSV (aliases/12h/A-B weeks, `;`/tab, per-row problems, duplicates, combined range, prompt bell schedule, no-header); occurrences (window+sort, odd/even, breaks + cancel/move, next/current vs cancelled); store (v4→v5 **in-place upgrade** — proven by timetable tables present while `classroom_courses` is absent, import + subject auto-create + idempotent re-import, save/override/clear/delete, invalid-data rejection incl. stale id, notifier fires, reminder settings). Red/green: `setLeadMinutes` originally threw synchronously (failing the awaitable contract) and was made `async`; the stale-id guards are covered by new assertions.
- **Quality gates:** `flutter analyze` → **0 issues**; `flutter test` → **69/69 passing** (51 prior + 18 new).
- **Deferred items unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — not touched.
- **Not started (Phases 1–3):** import wizard + preview UI, Schedule page + Library top strip, native Kotlin reminder engine (permissions, lead time, Skip/Snooze actions, boot restore, OEM battery guide, test reminder), backup/restore inclusion of timetable data, and on-device visual QA.

---

### Session 21: Timetable Feature Phases 1–3 — UI, Library/Settings Entry, Native Reminders & Backup

**Scope:** Build the owner-approved timetable surfaces and the native reminder engine on top of the Phase 0 core: import wizard, Schedule page, a contextual "Up next" card in the Library header, a Settings row, a Kotlin alarm/notification receiver (custom chime, heads-up, Snooze/Skip, boot restore, Test), and timetable data + reminder settings in backup export/restore. Feature stays isolated in `lib/features/timetable/`; other agents' files untouched.

- **Owner-locked reminder design:** high-**importance** heads-up notifications with a **custom short chime** (`android/app/src/main/res/raw/studli_chime.wav`, 0.9 s two-note E6/A6 — not the system default), **exact alarms** over a rolling ~14-day window with a `setAndAllowWhileIdle` fallback, **boot/update restore**, **Snooze** = one final ping at class start, **Skip** = silence only that one occurrence. No `flutter_local_notifications` (avoids the core-library desugaring risk) and no background recurrence maths — Dart expands the timetable into absolute-time occurrences and Kotlin only schedules/shows.
- **UI (Phase 1–2):**
  - `lib/features/timetable/timetable_pages.dart` (new): `TimetablePage` week view (today highlight, `_ReminderBanner`, per-class `ListTile` with an options menu for edit / add / cancel-today / undo-today / delete, empty state), `TimetableImportPage` (3-step wizard: copy-the-question → optional bell schedule → paste table + preview), `editTimetableClass` sheet, `showTimetableReminders` sheet, `_termSheet`/`_termRange`, and `TimetableStrip`.
  - `lib/features/timetable/timetable_reminders.dart` (new): `syncTimetableReminders(store)` pushes `reminderPayload(...)` to the native bridge; a silent no-op when the bridge is absent (tests/desktop).
  - `lib/ui/library_shell.dart`: `LibraryHome` renders `TimetableStrip` after the search entry; the shell calls `syncReminders()` on timetable changes and removes the listener in `dispose`. The strip hides itself (`SizedBox.shrink()`) unless a class is upcoming (window `today..today+6`; in-session shows the next class) and reads "Now · …" / "Up next · 9:00 pm · Calculus · D-1" with a tap-through to the Schedule page.
  - `lib/ui/settings_page.dart`: new `SectionLabel('Schedule')` + "Class schedule" row.
  - `assets/icons/calendar.svg` + `AppIcons.calendar` + `Sketch.calendar` (filled 24px glyph, `fill="currentColor"`).
  - **Layout defect fixed (owner-reported):** the class row's time column collided with the title; widened the time column 96→**108** with a `_timeGap = 14`, switched the time to muted `onSurfaceVariant` with tabular figures, and left-aligned the subtitle to `108 + 14`. The row now reads cleanly at the small emulator density. Also fixed a `setState(() => future = …)` returning-a-`Future` crash in two reload spots (block bodies).
- **Native reminders (Phase 3):**
  - `android/.../ClassReminder.kt` (new): `BroadcastReceiver` on channel `classes-v1` (`IMPORTANCE_HIGH`, custom sound URI to `R.raw.studli_chime`, vibration). `sync()` cancels the stored plan then re-arms future occurrences; `restore()` re-arms on `BOOT_COMPLETED`/`MY_PACKAGE_REPLACED`; `show()` posts the heads-up with a content intent plus two actions — "Remind at start" (`ACTION_SNOOZE`, reschedules at class start) and "Skip" (`ACTION_SKIP`, cancels that id and dismisses); `test()` posts a one-off sample. `schedule()` uses `setExactAndAllowWhileIdle` when permitted, else `setAndAllowWhileIdle`. PendingIntent identity is `ACTION_FIRE` + `id.hashCode()`.
  - `AndroidManifest.xml`: `SCHEDULE_EXACT_ALARM` permission + `<receiver .ClassReminder>` with `BOOT_COMPLETED` and `MY_PACKAGE_REPLACED` filters.
  - `MainActivity.kt`: channel handlers `timetableReminders`, `timetableTest`, `timetablePermission`, `timetableExactAlarmSettings`.
  - `lib/core/platform_bridge.dart`: matching Dart methods.
- **Backup/restore (`lib/core/backup_service.dart`):** export now writes a `timetable` map (`terms`/`classes`/`overrides`/`breaks`); `portableSettings` whitelists `timetableReminders`/`timetableLead`/`timetableStartPing` (deliberately **not** the transient, device-specific `timetablePausedUntil`); merge copies the four timetable tables; restore inserts timetable rows with id remapping (`termMap`/`classMap`/`subjectMap`, fresh `uuid.v4` on merge). Added timetable + settings-type validation.
- **Tests:** `test/timetable_test.dart` extended with a `reminderPayload` test (expects 3 occurrences over 14 days). `flutter analyze` → **0 issues**; `flutter test` → **70/70 passing**.
- **On-device verification (`emulator-5554`, debug APK built + installed):** Settings "Class schedule" row and Schedule empty state render; import wizard steps 1–3 work and saved 2 classes; the row layout defect is fixed; the Library strip appears/hides correctly ("Up next · 9:00 pm · Calculus · D-1"). Notification pipeline confirmed via `dumpsys notification --noredact` — channel `classes-v1` importance=4, `mSound` points at the bundled chime resource, heads-up shown; the real class fire posted with 2 action buttons ("Remind at start" / "Skip"). Exact alarms confirmed after granting the appop (`window=0 exactAllowReason=permission`). **Snooze** verified (tapping "Remind at start" scheduled a 21:00 fire). **Skip** verified deterministically by invoking the receiver action directly: the app's `CLASS_FIRE` alarms dropped 17→16 and the notification was dismissed.
- **Notes / follow-ups:** iOS reminders remain deferred (Android-first). The `unhandled element <metadata/>` test warning is pre-existing (c2pa metadata in `assets/studli/studli-empty-*.svg`), unrelated to this work. The QA emulator's wall clock was advanced via `adb root` + `date` during testing.
- **Deferred items unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — not touched.

---

### Session 22: Cold Launch Animation & First-Run Onboarding Edge Case

**Scope:** Complete the brand cold-launch animation and handoff to the library header, resolving the first-run onboarding edge case and ensuring rock-solid coordinate stability.

- **Root Cause & Architectural Challenge:**
  - On a fresh installation (`!store.onboarded`), `LibraryShell` builds `OnboardingPage`, which does not contain the `HeaderMonogram` slot (`HeaderMonogram.headerKey` is absent from the tree).
  - The initial handoff implementation assumed a target header slot was always measurable; without it, the mark remained frozen at scale 1.0 in the center and abruptly popped offscreen.
  - Additionally, `_appLayer` had a transient `Transform.translate(offset: Offset(0, 8 * (1 - t)))` that shifted the destination slot during the flight, causing an 8px jump when the monogram appeared.
- **Implementation:**
  - `lib/ui/cold_launch.dart`:
    - Added graceful dissolve-in-place (`opacity *= 1 - t`) for `StudliMark` when `_headerRect == null` (first-run onboarding), matching the wordmark fade while `OnboardingPage` fades in smoothly over `Motion.launchHandoff` (560ms).
    - Pinned `_appLayer` to pure `Opacity(opacity: t)` so that on subsequent cold launches, the header monogram slot stays fixed at its true coordinates (`top = 20.0`), giving sub-pixel landing accuracy with zero jump.
  - `test/cold_launch_test.dart`:
    - Onboarded store in the travel geometry test (`store.saveProfile({'name': '', 'complete': true})`) and aligned dy test assertions (`greaterThan(header.center.dy)`).
    - Added dedicated automated test `first-run without onboarding dissolves the mark in place` verifying that `StudliMark` remains centered, dissolves in place without exceptions, and unmounts as `OnboardingPage` takes over.
- **Quality Gates:**
  - `flutter analyze` → **0 issues**.
  - `flutter test` → **76/76 passing** (70 prior + 6 cold launch tests).
- **Deferred items unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — not touched.
 
---

### Session 23: Android Native Home Screen Widgets (M0–M8 Complete)

**Scope:** Implement 5 native Android home screen widgets for Studli strictly adhering to top 0.1% mobile interaction design, zero background Flutter engine overhead, and atomic state synchronization per the integration guide.

- **Widgets Implemented:**
  1. **Exam Countdown (`ExamCountdownProvider`):** Responsive 2x2 and 4x2 layouts; urgent accent highlight on $\le 3$ days; dynamic dot timeline track; secondary upcoming exam listings.
  2. **Next Class (`NextClassProvider`):** 4x2 layout; circular layer-list ring progress updating dynamically in the final 60 minutes and during lectures; done-for-today checkmark and next-day preview.
  3. **Continue Reading (`ContinueReadingProvider`):** Responsive 4x1 and 4x2 layouts; tactile book spines (paper, charcoal, warm orange); hanging bookmark ribbon dynamically positioned on API 31+.
  4. **Search & Quick Add (`SearchQuickAddProvider`):** 4x1 pill, 4x2 expanded with 3 action tiles, and narrow pill; instant deep links to Search, Note Editor, File Import, and Library.
  5. **Favorites Shelf (`FavoritesShelfProvider`):** 4x2 desk shelf; physical 3-book stack with alternating spines and item counts; analog tea mug illustration.
- **Architectural Implementation:**
  - **Zero Background Flutter Engine:** Native `RemoteViews` XML layouts + Kotlin `AppWidgetProvider`. No Jetpack Glance or Compose; no Flutter engine spawned from background widgets.
  - **Snapshot Synchronization:** Dart `WidgetSnapshotBuilder` writes clean JSON snapshot `widget_snapshot_v1` into SharedPreferences `HomeWidgetPreferences`. Hooked at all lifecycle points: database mutations, lifecycle changes (`paused`/`resumed`), import/restore.
  - **Self-Healing Boundary Scheduler:** `BoundaryScheduler` arms at most one inexact alarm (`AlarmManager.setAndAllowWhileIdle`, RTC type) for the next transition (midnight + 5s, class window 5-min step, or class end). Clock recalculations at render-time prevent stale displays even under aggressive OEM battery managers.
  - **Safe Deep Linking:** `DeepLinkRouter` handles cold and warm starts via `studli://app/<route>` with `FLAG_IMMUTABLE` and unique URIs, targeting `MainActivity` with `singleTop` launch mode.
- **Quality Gates & Tests:**
  - `.\gradlew.bat :app:testDebugUnitTest`: **11/11 Kotlin JUnit tests green** (`WidgetLogicTest.kt`).
  - `flutter test test/widget_snapshot_test.dart`: **6/6 Dart snapshot tests green**.
  - `flutter test`: **82/82 full suite passing** (76 prior + 6 snapshot tests).
  - `flutter analyze`: **0 issues**.
  - Target size budget: added $< 300\text{ KB}$ overhead with vector XML drawables and subset Satoshi font weights.
- **Deferred Items Unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — strictly untouched.

---

### Session 24: Navigation Bar Craft & Capsule Fluid Physics Overhaul

**Scope:** Fix the distorted navpill shape, resolve the translucent shadow bleed bug, upgrade the capsule morph and swell behavior to top 0.1% mobile craft, and maintain 100% test suite and static analysis integrity.

- **Root Causes Identified:**
  - `_squircle` in `lib/ui/nav_bar.dart` used an arbitrary cubic-bezier formula ($c = 0.55d$) spliced at the vertical midpoint. This caused pinched, bulging shoulders and flattened apexes instead of a smooth stadium/capsule.
  - The inner selection highlight filled the entire cell width (~91px wide vs 57px tall), looking like an awkward, oversized deformed box around the 24px icon.
  - In `_FrostShadowPainter`, `BlurStyle.normal` painted black shadow directly behind the capsule. Because `StudliFrost`'s fill is translucent (`alpha: .72`), `BackdropFilter` sampled these blurred dark pixels into the glass, creating a muddy halo along the bottom.
  - The outer bar squashed vertically by 7.5% (`navSurfacePressY = .075`) on touch, causing jittery flattening rather than an authentic micro-cushion.
- **Architectural Implementation:**
  - **Exact Capsule Geometry:** Replaced the flawed bezier curves with true mathematical stadium/capsule geometry (`RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2))`) in `_CapsuleClipper`, `_FrostShadowPainter`, `_RimPainter`, and `_IndicatorPainter`.
  - **Zero-Bleed Outer-Only Shadow:** Clipped out the capsule's interior using `PathFillType.evenOdd` so the drop shadow paints exclusively outside the capsule perimeter. `BackdropFilter` now samples only the underlying paper canvas, keeping the frosted porcelain paper pure `#fffefc`.
  - **Dual-Layer Ambient Shadow:** Implemented a soft close ambient contact shadow (`dy: 2.8`, `sigma: 6.3`) + deep diffuse floating elevation shadow (`dy: 8`, `sigma: 14`), creating physical depth without harsh edges.
  - **Standard Tailored Pill Proportions:** Resized the inner indicator to a modern standard capsule width (~72px, height 50px) with balanced cell margins, centered on the active tab item.
  - **Fluid Liquid Morph & Swell:**
    - Touch Down Swell: Added `_swell` spring (`Motion.gentle`) that swells the inner pill (+6px width, +2px height) on touch down and drag.
    - Directional Fluid Stretch: During tab navigation and drag scrubs, the pill dynamically elongates in the axis of motion with leading-edge bias and squash-and-stretch volume preservation ($1 - 0.16 \cdot \text{stretch}$ height compression).
    - Hairline Tactile Lit Rim: Rendered a fine hairline highlight stroke (`strokeWidth: 0.8`) with directional gradient along the inner pill boundary.
    - Micro-Cushion Response: Tuned `navSurfacePressX = .008` and `navSurfacePressY = .014` in `motion.dart` for a high-end physical cushion.
    - Physical Haptics: Added `HapticFeedback.selectionClick()` on tab changes.
- **Quality Gates:**
  - `flutter analyze`: **0 issues**.
  - `flutter test`: **82/82 full suite passing**.
- **Deferred Items Unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — strictly untouched.

---

### Session 25: Universal Android Class Notification Delivery & Reliability Fix

**Scope:** Solve class notification failure on real Android devices across Android 12, 13, 14, 15 and OEM distributions. Fix exact alarm scheduling, runtime permission checks, channel sound URI resolution, status bar wipe bug, and app resume re-arming.

- **Root Causes Identified:**
  - `AndroidManifest.xml` only declared `SCHEDULE_EXACT_ALARM`. On Android 13/14+ (targetSdk 34), this permission is denied by default unless manually enabled in system settings. `canScheduleExactAlarms()` returned `false`, forcing fallback to `setAndAllowWhileIdle()`, which Android's Doze mode batches and defers by 15–30+ minutes past class start times.
  - Runtime `POST_NOTIFICATIONS` permission was never requested when saving classes or enabling class reminders in the Timetable tab. When alarms triggered, `ClassReminder.kt` silently aborted because `areNotificationsEnabled()` returned `false`.
  - Notification channel audio URI used the volatile integer ID `R.raw.studli_chime` which can change across AAPT builds, breaking audio playback.
  - `ClassReminder.sync()` cancelled active status bar notifications whenever the app was opened or updated because it cancelled notification IDs alongside pending alarms.
  - Action buttons (`snooze` and `skip`) shared the exact same PendingIntent request code (`id.hashCode()`) as `fire`.
  - `ClassReminder` receiver did not listen to `TIME_SET` or `TIMEZONE_CHANGED`.
  - App background resume did not re-sync or extend the rolling reminder schedule.
- **Architectural Implementation:**
  - **Auto-Granted Exact Alarms:** Added `<uses-permission android:name="android.permission.USE_EXACT_ALARM" />` and `android.permission.WAKE_LOCK` to `AndroidManifest.xml`.
  - **Time & Zone Change Resync:** Registered `android.intent.action.TIME_SET` and `android.intent.action.TIMEZONE_CHANGED` on `ClassReminder` receiver.
  - **Channel v2 & Canonical Sound URI:** Upgraded channel to `classes-v2` with stable URI `android.resource://${context.packageName}/raw/studli_chime`, high importance, vibration, and public lockscreen visibility. Cleaned up legacy `classes-v1`.
  - **Separated Alarm & Notification Cancellation:** In `ClassReminder.sync()`, alarms are cancelled via `cancelAlarm()` without clearing active status bar notifications. Notifications are only dismissed when the user explicitly taps "Skip" or "Snooze".
  - **Collision-Free Request Codes:** Separated PendingIntent codes: `fire` (`id.hashCode()`), `snooze` (`id.hashCode() + 1`), `skip` (`id.hashCode() + 2`), `open` (`id.hashCode() + 3`).
  - **Permission Diagnostics & Auto-Prompt:**
    - `_ReminderBanner` queries `PlatformBridge.timetablePermission()` and displays an alert state (`"Reminders on · Enable Android notifications"`) with error tint if notifications are off.
    - Saving a class or toggling reminders on automatically requests `POST_NOTIFICATIONS` permission.
    - "Send a test reminder" now validates delivery and provides immediate user feedback.
  - **Resume Re-arming:** Added `syncReminders()` invocation in `LibraryShell.didChangeAppLifecycleState` on `AppLifecycleState.resumed`.
- **Quality Gates:**
  - `flutter analyze`: **0 issues**.
  - `flutter test`: **82/82 full suite passing**.
- **Deferred Items Unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — strictly untouched.

---

### Session 26: Timetable Class Sheet UX Overhaul & Pure Porcelain Layout

**Scope:** Eliminate friction in schedule setup by overhauling the "Add / Edit Class" screen (`editTimetableClass`), implementing multi-day recurring course creation, adding a custom tactile time drum picker with duration presets, real-time schedule conflict detection, "Add & add another" rapid setup mode, and battery optimization settings access.

- **Friction Points & Root Causes Identified:**
  - **Intrusive Term Popup:** A student adding their first class was blocked by a modal asking *"Name your term"* and *"How long does it run? 12 weeks / 16 weeks"* before they could type their class name.
  - **Merged Field Borders:** `TextField(room)` and `TextField(teacher)` were stacked vertically with 0px spacing, causing their outline borders to visually merge.
  - **Manual Colon Typing:** Time input required typing 24-hour strings with colons (e.g. `08:30`), prone to syntax errors and tedious on mobile keypads.
  - **Single-Day Entry Tedium (The COAL Problem):** University classes meeting multiple days a week (e.g., COAL 5 days/week) forced the student to open the sheet 5 separate times.
  - **Lack of Conflict Feedback:** No indication if a chosen time slot overlapped an existing scheduled class.
- **Craft & Architectural Implementation:**
  - **Silent Ongoing Term Auto-Initialization:** Implemented `repo.ensureActiveTerm()` which auto-creates an active, non-expiring term container (`My Schedule`, `startDay: null`, `endDay: null`) in SQLite if none exists. Removed `_termSheet` popup.
  - **Pure Porcelain Layout (No Cards):** Styled the sheet directly on Studli's authentic `#fffefc` porcelain paper with clean Satoshi typographic hierarchy, borderless hero title input, and zero nested cards.
  - **Ergonomic Room & Teacher Row:** Arranged Room and Teacher inputs side-by-side in a balanced horizontal row with an explicit 12px gap.
  - **Multi-Day Recurring Selection & Presets:** Added quick-jump preset pills (`Mon–Fri`, `MWF`, `Tue/Thu`) and 7 squircle day chips (`Mon`..`Sun`) supporting multi-day selection. Saving batches all selected days into SQLite with atomic sort order and single-sync reminders.
  - **Minimal Tactile Time Drum (`StudliTimePicker`):** Built a dedicated dual-capsule time picker (`STARTS` / `ENDS`) with smooth 12-hour wheel, 5-minute minute drum, AM/PM segmented pill, haptic tick (`HapticFeedback.selectionClick()`), and relative duration jumpers (`+50m`, `+80m`, `+1h30m`, `+2h`).
  - **Real-Time Schedule Conflict Detection:** Audits existing classes in the active term across all selected days; smoothly displays an amber alert pill (`⚠ Overlaps with [Subject] (start–end) on [Day]`) without blocking saving.
  - **"Add & Add Another" Rapid Setup Mode:** Added secondary action button that saves the multi-day class, syncs alarms, flashes a confirmation badge (`Added "[Title]" · Ready for next class`), and clears the title while keeping sensible time and day states ready for rapid sequential entry.
  - **Seminar Terminology:** Updated `_kindLabel` and `_kindName` to display `Seminar` instead of `Tutorial` while maintaining database compatibility.
  - **Direct Battery Optimization Settings Link:** Added action button on Class Reminders sheet triggering `PlatformBridge.batteryOptimizationSettings()` (`ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`).
- **Quality Gates:**
  - `flutter analyze`: **0 issues**.
  - `flutter test`: **84/84 full suite passing** (added 2 new unit tests in `test/timetable_test.dart` validating `ensureActiveTerm` auto-initialization and multi-day batch class scheduling).
- **Deferred Items Unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — strictly untouched.
 
---

### Session 27: Google Classroom Onboarding Visual & Screen 4 UI/UX Overhaul

**Scope:** Replace crude onboarding visual with authentic hand-drawn vector artwork, integrate teacher name extraction into Google Classroom clients, upgrade SQLite schema to v6, separate active from archived courses with smooth spring accordion behavior, and redesign State C with compact-first course cards and direct 1-tap download workflows.

- **Friction Points & Root Causes Identified:**
  - **Crude Onboarding Visual:** Step 6 of `onboarding.dart` blew up a 25×25px ink icon file (`screen-06b-0.svg`, 838 bytes) to 280dp, causing a blurry and jagged graphic that violated Studli's hand-drawn paper aesthetic.
  - **Missing Instructor Names:** Google Classroom courses were only identified by title and section. Cryptic course titles made it difficult for students to distinguish their classes without seeing their teacher's name.
  - **No Active vs. Archived Categorization:** All past, archived, and active courses were dumped into a single flat list, cluttering the student's daily workspace with obsolete classes.
  - **Download Dead-End & Modal Friction:** Enabling a course only showed a tiny text link "Preview download" that triggered an `AlertDialog`. If dismissed ("Not now"), there was no obvious primary download action, leaving the user confused about how to fetch their files.
  - **Space Waste in State C:** The previous list layout was vertically bloated with generic dividers and loose text buttons.
- **Craft & Architectural Implementation:**
  - **Bespoke Hand-Drawn Onboarding Artwork (`studli-classroom-onboarding.svg`):** Crafted a pure vector illustration (330×300 viewBox, exact `height: 280`) featuring Studli's signature `#FBECE5` blush organic backdrop, hand-drawn study folders and notebooks, Google Classroom chalkboard motif, and coral `#EB603C` stamp accents.
  - **Teacher Profile Extraction & Scopes:** Added `'https://www.googleapis.com/auth/classroom.rosters.readonly'` to `ClassroomConfig.scopes`. Updated `GoogleClassroomGateway.listActiveStudentCourses()` to query both active and archived courses and fetch teacher full names in parallel via `api.courses.teachers.list` with resilient fallback.
  - **SQLite Schema Migration (DB v6):** Added `teacherName TEXT NOT NULL DEFAULT ''` and `courseState TEXT NOT NULL DEFAULT 'ACTIVE'` to `classroom_courses` table with safe upgrade migrations in `library_store.dart` and persistence in `sync_repository.dart`.
  - **Active vs. Archived Separation:** Categorized courses into active student enrollments and archived classes. Archived courses are tucked beneath an elegant, nonbold accordion header (`Archived courses (N) ▾`) that stays collapsed by default and smoothly expands on demand.
  - **Compact-First Course Cards:** Every course card defaults to an ultra-clean, high-density compact row showing:
    1. Semibold course title
    2. Nonbold instructor name (`Waqas Ameer` or `Waqas Ameer · Section A`)
    3. Toggle switch to enable/disable sync
    4. Smooth rotating chevron arrow (`0.0` → `0.5` turns) that expands the card to reveal subject remapping, live download progress, direct "Download files" / "Sync now" buttons, and memory reset options.
  - **Direct 1-Tap Download Pipeline:** Eliminated the mandatory modal popup. Enabling an unsynced course immediately surfaces a prominent, primary **"Download files"** action button right inside the card that fetches materials directly and reports live progress.
- **Quality Gates:**
  - `flutter analyze`: **0 issues**.
  - `flutter test`: **85/85 full suite passing** (added new test verifying `ClassroomSyncRepository` teacherName/courseState persistence and retrieval).
- **Deferred Items Unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — strictly untouched.

---

### Session 28: Subject Book Spline Transition & Long-Press Modal Overhaul

**Scope:** Replace sterile desktop `showMenu` with a crafted tactile bottom action sheet (`SubjectActionSheet`), eliminate the 3-modal cascade on deletion, wire explicit long-press feedback directly on `SubjectBook`, and resolve the viewport tearing defect in `ContainerRoute` by stabilizing destination content alignment and smoothing the expansion curve.

- **Friction Points & Root Causes Identified:**
  - **False Drag Hostage Trap:** In `draggableBook`, `ReorderableDelayedDragStartListener` hijacked long-press gestures to initiate reorder drag. The book tilted -1.8°, scaled up, and buzzed with `Haptics.pickUp(medium)`, only showing a menu if released with zero finger movement.
  - **Sterile Material 3 Desktop Menu:** `anchoredActions` used `showMenu<String>` with plain `PopupMenuItem` text rows, lacking icons, squircle tactile styling, and visual craft.
  - **3-Modal Cascade on Delete:** Tapping "Delete subject" in `showMenu` called `manageSubject`, which opened a second bottom sheet asking "Edit or Delete", which then opened an `AlertDialog` confirmation.
  - **Peep-Hole Viewport Tearing in ContainerRoute:** `_ContainerTransform` used `OverflowBox(alignment: Alignment.topCenter)` inside a `Positioned.fromRect` tracking the book spine's screen rect. When opening a book near the bottom of the shelf (e.g. Y = 480), the top destination header was rendered at Y = 480 and shot upward to Y = 0 as the container expanded, creating a jarring clipping tear.
- **Craft & Architectural Implementation:**
  - **Tactile Subject Action Sheet (`sheet<String>`):**
    - Replaced `showMenu` with a custom bottom sheet on Studli's authentic porcelain paper surface.
    - Features a hero preview row with the book's cover art (`StoryArt`), subject title, total item count, and unread badge.
    - Tactile `PressScale` action tiles with bespoke `SketchIcon` assets:
      - 📖 **Open subject** (`Sketch.book`)
      - ✏️ **Edit subject** (`Sketch.edit`)
      - ➕ **Add material** (`Sketch.add`)
      - 🗑️ **Delete subject** (`Sketch.trash` in warm crimson error ink).
  - **Direct Deletion Flow:** Extracted `deleteSubjectFlow` from `manageSubject` in `subject_forms.dart`. Tapping "Delete subject" in the action sheet immediately launches the file disposition confirmation dialog, eliminating the redundant middle sheet.
  - **Explicit Long-Press Affordance:** Connected `onLongPress: () => anchoredActions(subject)` directly to `SubjectBook` so holding the book triggers the tactile sheet with `Haptics.pickUp` haptic feedback.
  - **Screen-Anchored Viewport Alignment (`_ContainerTransform`):**
    - Dynamically calculates `Alignment(alignX, alignY)` inside `OverflowBox` based on the expanding container's position relative to screen bounds and a subtle 16dp upward settling travel.
    - Destination header remains anchored at the screen top instead of teleporting upward from shelf coordinates.
- **Quality Gates:**
  - `flutter analyze`: **0 issues**.
  - `flutter test`: **85/85 full suite passing**.
- **Deferred Items Unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — strictly untouched.

---

### Session 29: Note Editor & Screenshot Subsystem Overhaul

**Scope:** Deep technical audit and production-grade implementation overhaul of the note editor (`lib/ui/note_editor.dart`), screenshot attachment display and lifecycle, bottom tool dock ergonomics, smart text highlight, and seamless auto-saving back navigation.

- **Root Causes & Failures Diagnosed:**
  - **Screenshot Removal State Failure:** In `attachmentActions`, selecting "Remove from note" called `attachments.remove(a)` and `edited()`. However, `edited()` only called `setState(() => dirty = true)` when `!dirty`. Since adding an attachment or typing already set `dirty = true`, `setState()` was suppressed, leaving the deleted image stuck on the UI. Additionally, removal used object reference equality rather than unique hash matching.
  - **The "Postage Stamp" Anti-Pattern:** Attachments rendered as tiny 74×54 px thumbnail `ListTile`s with raw filenames (`Screenshot_20261017.png`), requiring users to tap a 3-dots menu, wait for a bottom sheet, and tap "Open image" just to view study diagrams.
  - **Rigid PageView Carousel:** Multi-image notes rendered a fixed-height slideshow with manual arrow buttons `[<] 1 / 3 [>]`, hiding companion diagrams behind pages.
  - **Intimidating 3-Modal Back Navigation:** Tapping Back interrupted the user with an `AlertDialog` ("Keep your changes? Discard changes / Keep draft / Save note") rather than modern continuous auto-save.
  - **Awkward Floating Bar & Icon UX:** The bottom toolbar had 32dp floating margins, an intimidating 'X' button for hiding the keyboard, and an error toast on highlight when no text was selected.

- **Craft & Architectural Implementation:**
  - **Rock-Solid Screenshot Removal:** `removeAttachment` safely matches by `item['hash'] == targetHash`, invalidates the memory cache, clamps active indices, and explicitly triggers `setState(() { dirty = true; })` followed by draft persistence.
  - **High-Fidelity Media Cards & Direct 1-Tap Zoom:**
    - Single image: Bounded high-res hero card (up to 1200px maxEdge, height: 240) with rounded squircles (`16dp`), subtle border, and dark gradient caption overlay.
    - Direct tap anywhere on the image triggers fluid `ContainerRoute` / `Hero` zoom into `ImageViewerPage` with all peer note attachments.
    - Quick 1-tap delete button `(X)` overlaid in the top-right corner of each card.
  - **Horizontal Momentum Media Strip:** Multi-image notes render a smooth horizontal scrolling strip (`ListView.separated`) with `BouncingScrollPhysics`, keeping all diagrams accessible without slideshow pagination.
  - **Ergonomic Animated Keyboard Dock:**
    - Pinned flush to keyboard `viewInsets.bottom` with dynamic padding (10dp when typing, 20dp resting).
    - Replaced the confusing 'X' icon with a clean downward chevron for keyboard dismissal.
    - Smart highlight: if cursor is inside or adjacent to a word, tapping highlight automatically selects and highlights that word with zero error toasts.
  - **Seamless Auto-Saving Back Navigation:** Exiting the note silently auto-saves edits to SQLite and draft storage, eliminating the modal confirmation dialog.
  - **Targeted Regression Suite:** Added a test in `test/regression_test.dart` verifying high-fidelity screenshot rendering and instant removal on tap.

- **Quality Gates:**
  - `flutter analyze`: **0 issues**.
  - `flutter test`: **86/86 full suite passing**.
- **Deferred Items Unchanged:** Screen 4 illustration, Screen 15 tea cup, Screen 21 wax seal — strictly untouched.

---

### Session 30: Illustration Visuals & Light/Dark Mode Unification

**Scope:** Unify application-wide illustration assets to adhere strictly to the approved Screen 9 tactile design language (`studli-empty-all`, `studli-empty-pdfs`, `studli-empty-notes`, `studli-empty-images`). Redraw and upgrade Screen 4, create bespoke vector visuals for all empty states and search flows with matching proportions and dimensions, and wire dynamic color mapping so every illustration natively renders in Light and Dark modes.

- **Root Causes Diagnosed:**
  - **Style Discrepancy & Fragmentation:** General empty states and favorites relied on legacy assets (`screen-18-1`, `screen-20-1`) using bulky outlines and hardcoded muddy peach backgrounds (`#FBECE5`, `#F8D8CB`) rather than the approved porcelain card + coral accent visual grammar.
  - **Dark Mode Blinding & Non-Themed Rendering:** Old illustrations rendered via `StoryArt` lacked a color mapper, displaying near-black strokes (`#191817`) over blinding solid white fills against dark mode canvases.
  - **Dimensional Inconsistencies:** Search empty states lacked illustrations altogether or collapsed into solitary 28dp icons, causing sudden layout jumping compared to the 172dp centered subject empty states.
  - **Unsaved Backup State Disconnect:** `backup_pages.dart` used `studli-backup-art` when saved, but fell back to legacy `screen-16c-1` when un-saved.

- **Craft & Architectural Implementation:**
  - **Bespoke Vector Art Suite in Screen 9 Design Language:**
    - `studli-empty-general.svg`: The Pristine Study Ledger. An open hardcover binder tilted at -5° with Things-style squircle checkboxes, hand-stitched thread crosses, waveform study diagram, floating coral ribbon bookmark, drafting pencil, and tactile coordinate grid.
    - `studli-empty-favorites.svg`: The Curated Starred Index. Overlapping fanned study cards (-6° and +8°) pinned by an embossed coral star bookmark clip, harmonic curve chart, and margin rule.
    - `studli-empty-search.svg`: The Optical Loupe & Precision Text Scanner. Angled study document with folded dog-ear corner, fine vintage optical loupe with specular arc, and active coral keyword highlight pill.
    - `studli-backup-vault.svg`: The Archival Vault Folio. Sturdy portfolio folder with eyelet spine, figure-eight string tie closure with coral grommets, and archival index card.
    - `screen-04-0.svg`: Screen 4 & OCR Search Redraw. Full overhaul replacing muddy peach blobs with fanned study sheets, optical loupe over active OCR match, and crisp high-contrast "p. 12" coral pill badge.
  - **Universal Dimensional Consistency:**
    - Standardized empty state illustrations to a uniform 172dp width anchor across all flows (Library, Subjects, Favorites, Search, Timetable, Reader).
    - Unified backup page saved and un-saved states to width 150 with clean left-alignment.
  - **100% Native Light & Dark Mode Engine:**
    - Updated `_StudliArtColorMapper` in `lib/ui/design.dart` with comprehensive color substitution: `#111111` -> `onSurface`, `#fffdf9` -> `surface`, `#e9e7e1` -> `outline`, `#e5472b` -> `Color(0xffe5472b)`.
    - Wired `colorMapper` into `StoryArt` so all existing and future SVGs automatically theme dynamically in both Light and Dark modes.
  - **Tea Cup Untouched:** `studli-teacup-v2.html` and `icon-tea.svg` strictly preserved without modification.

- **Quality Gates & Verification:**
  - `flutter analyze`: **0 issues**.
  - `flutter test`: **86/86 tests passing (100% green)**.

### Session 31: End-to-End Motion Smoothness & Launch Pass

**Scope:** Make the whole app feel simple and buttery from first frame to file open; remove the peephole page transition and the launch-time opacity layer, and fix the double checkbox haptic. No new decorative motion.

- **Root Causes Diagnosed:**
  - **Peephole route:** `ContainerRoute` grew an opaque, rounded, shadowed rectangle from the tapped bounds and kept the destination transparent for the first `Motion.containerReveal` (35%) of the grow, then clipped it in an `OverflowBox` (a mask), not a scale. On device this read as a blank white rounded rectangle at the book slot, the book vanishing, then the page fading in — the cover never travelled.
  - **Launch block:** `main()` awaited `StudliMark.load()` (asset read + JSON parse) before `runApp`, and `ColdLaunch` wrapped the entire live `LibraryShell` in a full-screen `Opacity` driven by the handoff, forcing the whole app to re-composite during arrival.
  - **Header re-draw:** `HeaderMonogram` animated a 380ms ribbon unfurl on top of the launch handoff.
  - **Double haptic:** the checklist row fired `Haptics.checkbox` from both `CheckStrike` and the decorative `LivingInkCheckbox` on the same state change.
  - **Reader jank:** pdfrx mounted on the first pushed frame, parsing on the same thread that drove the route animation.

- **Craft & Architectural Implementation:**
  - **One page transition everywhere:** Deleted `ContainerRoute`, `_ContainerTransform`, `onOpenFrom` plumbing (library rows, search result cards) and the container motion tokens. Subjects, files, notes, imports and search opens now use plain `MaterialPageRoute`, which the app theme already maps to Android U fade-forwards + predictive back. `StudliPageTransitions` now passes a transparent `fallbackColor` so the fallback never paints an opaque sheet behind the outgoing page (fixes the ListTile ink assertion and the hidden-under-sheet feel).
  - **Cold launch rebuilt:** `runApp` is immediate; the brand vector warms in the background. The live shell mounts and is fully visible under an opaque paper sheet, so it is never opacity-scrimmed. Handoff shortened (brand beat 140ms, travel 360ms), then the sheet dissolves under a 180ms veil while the real header mark takes over. `HeaderMonogram` draws the complete mark immediately.
  - **Reader engine timing:** pdfrx now mounts when the reader route's arrival animation completes (or immediately when already settled/reduced), with the paper skeleton covering the short wait. Listener is detached on dispose.
  - **Haptics:** only the interactive control buzzes; `CheckStrike` and a `LivingInkCheckbox` with `onChanged == null` stay silent even though `LivingInkCheckbox` still owns its tick when interactive.

- **Quality Gates & Verification:**
  - `flutter analyze`: **0 issues**.
  - `flutter test`: **86/86 tests passing**; `cold_launch_test.dart` asserts the mark travels and lands, and `motion_test.dart` asserts the page route builds **no** `OverflowBox`/`ClipRRect` peephole.
  - **Emulator (profile, `Studli_QA`, software GPU):** cold `am start -W` **5.4s** (was 7.9s after install); `Skipped 85/102 frames` only during engine+first-build startup; **zero** skipped frames on subject open and on file (PDF) open; no Flutter/RenderFlex/ListTile errors in logcat. Screenshots: `screenshots/fix-library.png`, `fix-subject.png`, `fix-reader.png`.

---

### Session 32: Navigation Lens Geometry, Continuous-Squircle Shape & Liquid Morph

**Scope:** Upgrade the nav bar's inner selection lens only — fix the off-centre/mis-shaped indicator, adopt Apple's continuous (superellipse) corner, and rebuild the liquid morph, press feedback, touch intent and haptics — in `lib/ui/nav_bar.dart` + `lib/ui/motion.dart`. The outer frosted capsule and its shared clipper are untouched (so the reader chrome is unaffected). No new decorative motion.

- **Root Causes Diagnosed:**
  - **Off-centre lens:** the icons `Row` used `Expanded` centres (`(i + .5)·W/4`) while the lens used its own cell grid (`(W − 2·inset)/4`) with a different origin, leaving the pill ~2.6 px off the icon centre (the reported "misaligned under the selected tab").
  - **Wrong shape:** the lens was a pure `RRect` stadium — an abrupt circle→line tangent — not the soft-shouldered continuous corner iOS 26 uses.
  - **Clipped at the end tabs:** a forward-stretched lens on tab 0/3 could poke past the bar's safe width and be flat-clipped by `StudliFrost`'s `ClipPath`.
  - **Coarse touch:** the drag gate used `kTouchSlop` (18) with no direction guard, so a mostly-vertical press could hijack the pager.
  - **Flat morph:** stretch was a direct `|v|·0.075` clamp with no spring, so it appeared/disappeared abruptly instead of overshooting and relaxing.

- **Craft & Architectural Implementation (`nav_bar.dart`):**
  - **One geometry for icons and lens:** the icons row is now wrapped in `Padding(horizontal: _indicatorInset)` and both the painted centre and the tap bins derive from the same `cell = (W − 2·inset)/4` grid — the lens centre now lands **pixel-perfect** under the active icon (measured 68.5 px icon vs 69 px lens centre on `emulator-5554`).
  - **Continuous squircle lens:** added `_indicatorPath()` built on Flutter's engine primitive `ui.RSuperellipse` (`Path.addRSuperellipse`) — the `.continuous` corner style. `tailShrink` + `dir` tighten only the trailing end while gliding (the leading-heavy "drop"); at rest it is a symmetric continuous capsule.
  - **Spring-chased liquid morph:** new `_stretch` spring (`Motion.navStretch = withDurationAndBounce(280 ms, bounce .28)`) chases `|v|·Motion.navStretchGain`, so the lens keeps elongating a beat after arrival and settles with a soft wobble. Elongation is capped at `cell·.24` with volume-preserving squash (`height·(1 − .12·stretch)`) and a forward centre bias (`dir·extra·.42`, with `dir` saturated smoothly). The rect is **clamped inside the bar** so the lens can never be clipped.
  - **Press feedback, glide on release:** the lens stays put on press — the pressed icon sinks 7% (`_pressedCell`) and the lens swells in place (+6 px width, +3 px height, `_swell`). It glides to the new tab only on release, driven by the pager-following `_pos` spring (no preview jump, no backwards snap).
  - **Touch intent & haptics:** drag gate lowered to a custom `_dragSlop = 6` with a horizontal-intent guard (`dy > dx` aborts), a `selectionClick()` tick each time the lens crosses a tab, and haptics gated by `MotionScope.hapticsOf`. Reduced motion zeroes stretch/preview and snaps the lens.
  - **Outer capsule polish:** `navSurfacePressX/Y` retuned to `.006/.018` for a subtler press cushion (outer clipper/shape unchanged).
- **Quality Gates & Verification:**
  - `flutter analyze`: **0 issues**.
  - `flutter test`: **86/86 tests passing** (incl. the nav drag-scrub, flick-projection, reduced-motion and large-text a11y nav tests).
  - **Emulator (`emulator-5554`, 411×891):** pixel-measured icon centres `68.5 / 159.5 / 250.5 / 341.0` vs lens centre `69` (tab 0) and `341` (tab 3) — within 0.5 px, with symmetric ~11 px end margins; verified release-only behaviour (holding a different tab leaves the lens put, then it glides on release) and mid-drag elongation/squash. Evidence: `screenshots/nav-new-rest.png`.
- **Formerly deferred artwork:** superseded by Session 34. Screen 4 and the Screen 15 tea cup were already implemented; Screen 21 wax seal was completed there.

### Session 33: Deep Coverage Audit (G1-G7, audit only, no app code changes)

- **Scope:** closed the six coverage gaps left by the first audit pass and added a drift check (G7).
- **G1 Classroom (code + tests):** traced dedupe, token-refresh, 403 and export paths; 7/7 `classroom_sync_test.dart` tests pass. Found CS1 (MD5 duplicates marked done but not linked to the course subject), CS2 (`connecting` phase stranded; `invalid_grant` not mapped to `needsReconnect`), CS3 (every preview re-hashes every local file), CS4 (10 MB Google-native export / admin-block 403 get generic rows). No live Google account available.
- **G2 Reminders (device):** exact alarms confirmed (`exactAllowReason=policy_permission`); `USE_EXACT_ALARM` keeps alarms exact even with `SCHEDULE_EXACT_ALARM` denied (Play policy risk); timezone change to `Asia/Dubai` left alarms one hour early until the app was foregrounded; boot restore works but `BOOT_COMPLETED` delivery lagged ~37 s on this AVD; `force-stop` cancels alarms.
- **G3 Import/search (device):** imported a 40-page text PDF and a 6-page image-only PDF via DocumentsUI; DB reached 52 materials / 1,097 pages / 7,901 tokens; in-app search found `mitochondrial27` (page 27) and ML Kit OCR token `scannedquokka3` (page 3). Highlight omits the trailing digit (IM2).
- **G4 Nav blur (profile build):** SurfaceFlinger frame deltas showed full vs lite at median 19.9 vs 19.7 ms and p90 35.7 vs 37.9 ms - no measurable win on this emulator; lite remains a manual option. The `nav-0` integration test is stale.
- **G5 Accessibility (device):** TalkBack exposes Library/Search/Favorites/Settings as 91x64 dp buttons; the subject header is one 411x240 dp button whose label repeats "Add material"; light muted-on-container contrast is 4.30:1; 200% text does not clip.
- **G6 Backup (installed APK + runtime):** `allowBackup=false`, `fullBackupContent=false`, all data-extraction domains excluded; `bmgr backupnow` returns "Backup is not allowed" - only the in-app unencrypted archive protects the library.
- **Quality gates:** `flutter analyze` - 0 issues; `flutter test` - 86/86 pass.
- **Device state after pass:** profile APK installed (same package, data preserved), TalkBack disabled, font scale 1.0, `motionTier=full`, timezone `Asia/Karachi`, class reminders re-armed correctly. No user data or referenced assets deleted.
- **Deliverable:** all evidence and severities are now in `audit.md` section 9 and the priority plan.

### Session 34: Former Deferred Artwork Completion

- **Directive:** the owner removed the artwork deferral. Screen 4, Screen 15 tea cup and Screen 21 wax seal are now active product surfaces; no active rule may defer them.
- **Investigation:** `screen-04-1.svg` and `icon-tea.svg` never existed in git history. Screen 4 uses `screen-04-0.svg` (search/onboarding), subject empties use `studli-empty-*`, and the tea cup is `lib/ui/tea_cup.dart`. No duplicate assets were invented.
- **Screen 21 wax seal:** added `assets/studli/screen-21-stamp.svg` (fixed red/cream, irregular wax blob, embossed ring, “S” monogram; no filter or bounding-box halo). Replaced `_WaxSealPainter` in `backup_pages.dart` with `ThemedStudliArt('screen-21-stamp')`, cropped the viewBox to the artwork, and settled on a 64 px optical size.
- **Motion:** the saved receipt uses a 460 ms `TweenAnimationBuilder` stamp-in (scale .8→1, slight rotation, `Curves.easeOutBack`); `Motion.reduced(context)` short-circuits the duration to zero.
- **Instructions:** removed the deferral section from `AGENTS.md`, `.agent/rules/studli-rules.md` and `.cursorrules`; renumbered the quality gate and corrected stale “23/23” test copy. Updated the three stale plan references in `STUDLI_FEEL_AUDIT_AND_UPGRADE_PLAN.md`.
- **Verification:** `flutter analyze` 0 issues; `flutter test` 86/86 pass. Debug x64 APK built/installed over the existing app without data loss. Backup save flow re-run twice; light-theme receipt and search-empty state captured; tea cup renders on the library surface. Evidence: `screenshots/art-backup-saved3-light.png`, `art-search-empty-light.png`, `art-teacup-light.png`.
- **Device state:** `Studli_QA` / `emulator-5554`, light theme, TalkBack off, font scale 1.0, 52 materials (1,097 pages / 7,901 tokens). Test backups remain in `Download/studli-audit`.
- **Remaining external dependencies:** live Classroom needs a test Google account and a non-blocked tenant; Doze/OEM autostart needs a physical Android phone; real frame pacing needs a physical 60/120 Hz phone. Batch import, image-viewer and landscape checks are not blocked.





---

### Session 35: Audit Batch 1 � P1 correctness, trust and performance fixes (audit.md M1, V1, V2, L4, L1, L2, H3, TR2 + P2 V3, V4 + P3 M2, M3, M4)

**Scope:** Implement the first ~30-35% of `audit.md` (13 items) as production code, not patches: navigation truth, dark-mode book covers, a dead-end-free subject search, an honest reader error state, a search that does not eat the frame budget, lists that never wait on the disk, one haptic per gesture, and a Play-safe alarm permission.

- **Audit items closed:**
  - **M1 (same-tab reselect):** `StudliNav` only called `onSelected` for a *different* tab, so re-tapping Library did nothing. The nav now always reports the tap and the shell owns the meaning: `select()` pops the library stack to its root and scrolls the tab back to the top.
  - **V1 (dark-mode ink cover):** `StoryArt` remapped the SVG ink/paper onto the theme, so an ink cover became a dark slab and its title vanished in dark mode. `StoryArt` gained `fixedColors`; book covers (`screen-09a-3/4/6`, `screen-09d-3/5/7`) keep their own ink/paper/orange palette, and the label colour is derived from the cover itself.
  - **V2 (All Subjects dead end):** the page filtered with `.where(...)` and rendered nothing for a miss. It now has a real empty state ("No subject matches �zzz�." + Clear search), a clear (x) affordance in the field, an "empty shelf" state with a Create subject action, and it reloads when the library changes.
  - **V3 (redundant "View all N"):** the shelf already shows every subject, so the row implied hidden content. It is now an honest **"Find a subject"** entry (search icon + label) that keeps the subject-search surface reachable instead of orphaning V2's fixed page.
  - **V4 (two add buttons):** the subject page showed a "+" in the heading and another in the app bar. The heading button is gone; the app bar keeps the single, always-visible action.
  - **L4 (reader error taxonomy):** a cancelled password prompt was reported as "This PDF could not open. The copy may be damaged." and the dock stayed on "Opening�" forever. The reader now separates **locked** (password) from **corrupt**, and the dock becomes a failure dock with "Enter password" / "Choose file again" instead of a dead page counter. Retrying rebuilds the document reference so the engine asks again.
  - **L1 (search off the UI isolate):** the typo scan compared up to 2 000 vocabulary words per term on the UI thread. Scoring now runs in a worker isolate (`Isolate.run`) once the vocabulary is wide enough to be worth it, and the search debounce was raised to a 250 ms settle.
  - **L2 (lists never wait on the disk):** `materials()` awaited `File.exists()` per row before the first frame. Lists now load from the database only and probe the disk afterwards (`missingFileIds`, batched), with a quiet row skeleton while the list arrives. The import, search-index, image-viewer and deep-link paths were switched to the same non-blocking read.
  - **H3 / M2 / M3 / M4 (haptics):** the timetable and time picker called `HapticFeedback` directly, bypassing the user's haptic switch; `Haptics` also gated on `accessibleNavigation`, which silenced every haptic for TalkBack users. All haptics now go through `Haptics` (new `select` kind), the wrong gate is gone, the nav no longer ticks per tab or per drag boundary, the double checkbox tick is gone, the drag no longer buzzes twice, and picking the first file in a list is a lift rather than a tick.
  - **TR2 (Play-safe alarms):** `USE_EXACT_ALARM` was removed from the manifest. `SCHEDULE_EXACT_ALARM` (user-grantable) stays and `ClassReminder` keeps its inexact fallback when the grant is missing.

- **Deviation on V3 (deliberate):** the audit offers "drop the row" as the V3 fix. Dropping it would have orphaned the All Subjects page that V2 (P1) requires, so the row was rewritten to state the action it performs instead of implying hidden subjects. Documented here so the next session does not "re-fix" it.

- **Two adjacent defects found while verifying (also fixed):**
  - A material row whose file had vanished printed “Unavailable · Tap to relink” **twice** (the subtitle and the coverage line). `MaterialRow` now prints the coverage line only when the state is not already shown.
  - The selection count chip in the nav bar lagged one selection behind (“1 selected” while the chip said 1, then the chip stayed at 1 after the second pick). The count was published straight from `build()`, which is illegal for another widget's `ValueListenableBuilder`; it is now published after the frame, so the chip matches the heading.


- **Quality Gates:**
  - `flutter analyze`: **0 issues**.
  - `flutter test`: **88/88 passing** (2 new tests in `test/core_test.dart`: typo matching inside a 300-word vocabulary, which exercises the worker-isolate path, and the new non-blocking list/missing-file contract).
  - `emulator-5554` (411x891 @160, `Studli_QA`): library shelf, All Subjects empty state and clear button, subject list, reader lock state and its failure dock, same-tab reselect, search results, and the dark-mode covers were each verified by capture; the missing-file row was verified by removing a file from the store and watching the label appear after the first frame.

- **Device state after the pass:** `Studli_QA` / `emulator-5554`, dark appearance (set in-app for the V1 check), TalkBack off, font scale 1.0, 52 materials. The file removed for the L2 check was restored.


### Session 36: Audit Batch 2 - trust, capture, terminology and parity (audit.md U1, C4, L3, X7, V6, U2, C1, X1, M6, X3, L6, V5, L7, BK1, AX2, TR1, CS1, CS2, CS3, L5, C5, V9)

**Scope:** The next slice of `audit.md` (22 items, L7 partly). Same rule as Session 35: production code, not patches, and every claim checked on the running app.

- **Audit items closed:**
  - **U1/C4 (destructive and error semantics):** `colorScheme.error` was body text, so the most dangerous row in the app looked like every other row. The theme now has one semantic tone (brick `#c0392b` in light, ember `#ff8a68` in dark), the destructive rows wear it with their icon, and input errors use the same tone with a matching border. `lib/core/app_failure.dart` is the new taxonomy (permission, password, unsupported, missing, corrupt, network, unknown); the reader uses it, `readableError()` is built on it, and `FailureNotice` renders every failure the same way.
  - **L3/X7 (index status split):** `count(pending: true)` counted failed items, so the promise never dropped and the nav badge disagreed with the search line. `IndexStatus` now splits waiting from failed, a failed item gets its own message and a **Retry**, and `LibraryStore.requeueFailed()` requeues them in one commit. The badge and the search line read the same object.
  - **V6 (the nav over the keyboard):** the floating chrome rode above the keyboard and covered the results being typed. It now steps aside while a text field has focus, and every list pads itself past the chrome and past a keyboard the platform reports as an inset. The window is resized for the keyboard on this device rather than reporting an inset, so the focus of a text field is the signal the shell uses (`listBottomPadding` in `design.dart`). Consequence: switching tabs from the keyboard now needs the keyboard dismissed first, and the visual test was updated to match.
  - **U2 (search result actions):** every result carries a star toggle and an overflow button with their own labels; the long-press accelerator stays.
  - **C1 (terminology):** a library row is a **material**; a **file** is the original on disk. The rule is documented on `MaterialItem` and the strings across the shell, subject book, import page, reader, search, settings and Classroom follow it.
  - **X1 (import entry point):** the Library add button and a new add action on the All Subjects page open a short chooser: **Add material** or **Create a subject**.
  - **M6 (note editor):** Back no longer commits silently. The editor keeps its draft and asks (**Keep editing** / **Discard changes** / **Save and close**); **Done** is the single commit. An empty note is never stored as a draft, so clearing a note cannot shadow the saved one, and an emptied note offers to be deleted.
  - **X3/L6/V5/L7/BK1 (backup and restore):** the restore options are plain ("Add to this library" / "Use the backup instead") with the consequence in words; the native restore picker only offers archive types and a non-backup is refused with "That is not a Studli backup"; the backup page pins its primary action to the bottom and states plainly that **the file is not encrypted** and that **Android backup and device transfer are off**; the privacy page says the same. L7 is half closed: the warning ships, the optional passphrase encryption still needs an AEAD dependency and a new container format (a product decision, not a copy fix).
  - **AX2 (subject header):** the header is a plain heading (a `Semantics` header) and the add action is announced once, on the real button. The old 411x240 dp button was already gone with V4; the dump now shows a non-clickable header and a single add action.
  - **TR1 (timezone):** reminders keep their wall-clock time (calendar day + minute) beside the epoch, and `ClassReminder` re-resolves them in the current timezone of the phone on `TIMEZONE_CHANGED` / `TIME_SET`, so a class fires at 20:45 wherever the phone is.
  - **CS1/CS2/CS3 (Classroom):** a duplicate is no longer "done" while the course subject is empty (the sync copies the material into the course subject and links the row to that copy); a failed action puts the page back where it was and an auth-family failure (`invalid_grant`, 401) moves it to `needsReconnect`; each material keeps the hash Google Drive reports (schema v7), so a preview reads stored hashes instead of re-hashing the library.
  - **L5 (indexer notifications):** the throttled progress value still coalesces, but every finished item is queued for its own row notification.
  - **C5/V9 (parity and the launch window):** the snack bar and the other inverse surfaces follow the theme instead of staying on the light-mode ink, and the app appearance is mirrored into the launch window (`PlatformBridge.setLaunchTheme`). The Android 12+ system splash is owned by the platform and still shows the system night mode on this API 35 emulator; the app window and the cold-launch screen follow the in-app choice from the first app frame.

- **Deliberate deviation on L7 (recorded so it is not re-fixed):** the audit asks for optional passphrase encryption. Shipping it needs a new AEAD dependency and a new container format, which changes the file a user saves. This session shipped the warned plain default instead and says so on the page; the encryption itself stays open.

- **Quality gates:**
  - `flutter analyze`: **0 issues**.
  - `flutter test`: **96/96 passing** (new focused tests: the subject header semantics in `test/accessibility_test.dart`; the index status split and the failure taxonomy in `test/core_test.dart`; the search result actions and the note editor discard path in `test/interaction_test.dart`; the wall-clock reminder fields in `test/timetable_test.dart`; the stored hash, the copy and the connect phase in `test/classroom_sync_test.dart`).
  - `emulator-5554` (411x891 @160, `Studli_QA`): the add chooser, the search result actions while typing (nav hidden), the backup page with its two notices, the destructive tone on the subject sheet, the note editor leave dialog and a discarded draft, and the light/dark switch were each verified by capture or by a uiautomator dump. The Kotlin changes compile in a debug APK. Captures: `screenshots/s36-add-choice.png` (add chooser), `screenshots/s36-search-typing.png` (result actions, chrome stepped aside), `screenshots/s36-backup-dark.png` + `s36-backup-dark2.png` (backup page), `screenshots/s36-note-discard.png` (leave dialog), `screenshots/s36-subject-sheet.png` (destructive tone), `screenshots/s36-settings-light.png` (light mode).

- **Device state after the pass:** `Studli_QA` / `emulator-5554`, dark appearance (restored after the light-mode check), TalkBack off, font scale 1.0, 52 materials.

- **Still open in `audit.md`:** X2 (camera scan), the L7 encryption itself, L8/L9, M5/M7, U3/U4/U5, X4/X5/X6/X8, C2/C3/C6, S2/S3, V7/V8, AX3, CS4, IM2, NB1/NB2, and the M6 polish in the note toolbar.

### Session 37: Audit Batch 3 - one empty state, one tab rule, encrypted backups (audit.md U3, C2, V7, X5, L7, AX3, L8, L9, M5, U4, IM2, NB2, CS4, C3, C6)

**Scope:** The next slice of `audit.md` (15 items, L7 completed). Same rule as Sessions 35 and 36: production code, not patches, and every claim checked on the running app.

- **Audit items closed:**
  - **U3 (one empty state):** `EmptyState` now carries the reason (`nothing yet`, `nothing matched`, `failed`), names the query when there is one, and always offers the way back. The Favorites pane says which of its three situations it is in - nothing saved, a search that hid everything, or a type filter that hid everything - instead of showing the "star a file" invitation while a filter is active. Search, All Subjects, the subject page, the reader, the Classroom and the timetable use the same shape.
  - **C2 (one tab rule):** the shell has three named handlers now: `tapTab` (a person tapped a destination - the tab you are on goes up: the Library pops back to the shelf, every other tab scrolls back to the top), `goToTab` (a link or a jump) and `showTab` (the tab changed). The widgets say the same thing: `StudliNav.onTap` and `MotionPager.onSettled` replaced two `onSelected` callbacks that meant different things.
  - **V7 (the timetable):** a room reads as a place everywhere it appears - "Room D-1", "Room Lab 2" - through one helper (`timetableRoomLabel`). Today's classes sit on a raised sheet, so the day you are in is the day you can find. The page keeps one name: the app bar says "Schedule" and the heading carries the voice ("Your week.").
  - **X5 (continue reading):** the Library header carries the row - "Continue · title · page 12 of 40" - with a dismiss button that puts it away for good. It follows a pointer of its own (`continueItem`), because the launch-time pointer (`resumeItem`) is spent as soon as the reader is closed; dismissing the card clears both. The title gives way before the page number, so the place in the document is always readable.
  - **L7 (the encryption half, completed):** **plain stays the default** (a backup nobody can open is worse than one anybody with the file can read) and encryption is a deliberate switch on the create-backup page; the file name says `-encrypted` and the risk notice changes with it. The container is new (`lib/core/backup_crypto.dart`): a header (magic, version, cipher, salt, base nonce, JSON with the KDF parameters, the size and the chunk count) followed by 1 MiB chunks, each AES-256-GCM encrypted with its own nonce and authenticated with the header and the chunk number as extra data. The key comes from the passphrase through PBKDF2-HMAC-SHA256 (100 000 rounds, a fresh salt per file). The plaintext is the ordinary zip, so a plain and an encrypted backup restore through the same code; restore asks for the passphrase before it opens anything and says "That passphrase does not open this backup." when it is wrong. The AEAD is `cryptography` (pure Dart), so the app and the tests use one implementation.
  - **AX3 (muted text):** the light muted tone is now `#6f6c65` - 4.84:1 on a raised container and 5.20:1 on paper - so a hint on a field is readable in both themes. The contrast is computed from the theme tokens in the test suite, so the token cannot drift back below AA unnoticed.
  - **L8 (storage scopes):** both numbers are named on the Settings card and on the Storage page - "Library files" and "With search index and working copies" - each on its own line, so neither wraps.
  - **L9 (search rows):** the trash is emptied when the ten second undo window closes (`collect()`, called before a list is read) instead of waiting for the next launch, and `pruneSearchRows()` sweeps any search row whose material is gone, which also covers a library written by a build without the cascade.
  - **M5 (modal layers):** in dark mode a sheet (and a dialog) sits on its own step above the page and the scrim behind it reads as a layer you can dismiss. The light theme keeps the plain paper sheet.
  - **U4 (note toolbar):** four tools, one meaning each - write, style, highlight, image - and the body's "Edit note text" pill is gone, so there is one way into the text. The checklist block lives in the style sheet next to the other blocks. The keyboard is put away with a word: while a text field holds the focus, the app bar says "Hide keyboard" (the focus, not the window inset, is the signal on this platform - V6).
  - **IM2 (the highlight):** the marker was measured with a `TextPainter` of its own while the words are drawn by a `RichText`; the two lay the text out differently (the rendered text carries the ambient letter spacing, the standalone painter does not), so the box for a match that ended at a line end stopped short and the last characters fell outside the marker, where the ink-coloured letters were invisible on the dark surface. The marker is now measured on the paragraph that draws the words, so the marker and the text can never disagree.
  - **NB2 (the stale integration test):** the nav destinations carry a stable key each (`nav-0` … `nav-3`), and the test sets up its own preconditions - native navigation on and the font scale at 2.0 through the platform dispatcher - instead of hoping the device is already in that state.
  - **CS4 (Drive):** Drive's own reason is read out of the error body and named (`lib/features/classroom_sync/drive_failures.dart`): too large to export, a school that blocks downloads, a missing permission, a file that is gone, a rate limit, a service failure. Each has a sentence that says what to do next, and only a rate limit or a service failure is retried. The size pre-check was deliberately **not** done: Drive reports the size of the source document, not of the exported PDF, so the export cap cannot be checked before the export.
  - **C3 (titles):** the rule is written down on `PageHeading`: a page has one name, the app bar carries it and the body heading carries the app's voice and never repeats it. The schedule page's error state was the one page that repeated itself and now says "Your week.".
  - **C6 (feedback vocabulary):** with M4 and H3 closed, the code and the promise agree; the vocabulary in `motion.dart` names its six moments (tick, lift, settle, favourite, selection, failure) and says plainly that frequent actions stay silent.

- **Deliberate decisions on L7 (recorded so they are not re-litigated):** plain stays the default and encryption is opt-in, because a backup nobody can open is worse than one anybody with the file can read. The container is chunked so a large library never has to fit in memory, and the header, the chunk number and the total size are authenticated as extra data, so a changed header, a swapped chunk or a truncated file fails to open instead of opening with holes in it. The export size cannot be pre-checked, because Drive reports the source size and not the size of the exported PDF.

- **Quality gates:**
  - `flutter analyze`: **0 issues**.
  - `flutter test`: **131/131 passing** (new focused tests: `test/backup_crypto_test.dart` for the encrypted container and the service round trip; `test/library_states_test.dart` for the empty-state pattern, the continue card and the search-row cleanup; `test/navigation_test.dart` for the tab rule and the nav keys; `test/note_editor_test.dart` for the tool dock; `test/timetable_week_test.dart` for the room label and today's raised row; `test/theme_test.dart` for the muted tone and the modal layers; `test/highlight_test.dart` for the marker; `test/drive_failures_test.dart` for the Drive taxonomy).
  - `emulator-5554` (411x891 @160, `Studli_QA`): the search marker over `scannedquokka3`, the continue row in the Library header, the Favorites empty state and its **Clear search** reset, the note editor's four tools and its **Hide keyboard** action, the schedule page with **Room D-1** and today's raised row, the backup page with the passphrase switch and its two fields, the Settings storage scopes, and the lifted sheet and dialog in dark mode were each verified by capture. Captures: `screenshots/s37-search2.png` (marker), `screenshots/s37-library2.png` (continue row), `screenshots/s37-fav3.png` + `s37-fav4.png` (empty state and reset), `screenshots/s37-note3.png` (tool dock, Hide keyboard), `screenshots/s37-timetable.png` (Room label), `screenshots/s37-backup3.png` (passphrase), `screenshots/s37-settings.png` (storage scopes), `screenshots/s37-sheet.png` + `s37-discard2.png` (lifted layers).

- **Device state after the pass:** `Studli_QA` / `emulator-5554`, dark appearance, TalkBack off, font scale 1.0, 52 materials. A debug build of this code is installed.

- **Still open in `audit.md`:** X2 (camera scan), U5 (large text and tablet, needs a real tablet), M7 (display-metric change), X4 (notification channels and the backup reminder rhythm), X6 (onboarding length), X8 (a dev-only seed reset), S2/S3 (the sound identity), V8 (the search highlight palette, accepted as is), NB1 (auto-lite, needs a low-end device), and the optional home-screen widget behind X5.

### Session 38: Add exam sheet overflow and dark-theme correction — 2026-10-22

**Scope:** The approved first fix from the visual catalog pass. No unrelated screen was changed.

- **Root cause:** `DropdownButtonFormField<String?>` in `lib/features/exams/exam_sheet.dart` had no `isExpanded`, so the field measured itself against the longest subject item. On the 390-wide test surface the long subject forced the row to 1016 px beyond its constraint. The sheet also painted a fixed paper surface and fixed light field fills while inheriting dark-theme text colors, which made the dark-mode form unreadable.
- **Fix:** Added `isExpanded: true`; each dropdown item is now `maxLines: 1` with `TextOverflow.ellipsis`. The sheet now reads its surface, fills, title, error and button colors from `Theme.of(context)` / `ColorScheme` instead of hardcoded `paper`, `ink` and `#f7f6f2`. Light-mode rendering is unchanged.
- **Regression:** `test/exam_sheet_layout_test.dart` creates a long subject in a real FFI database, opens the sheet at 390x844, and asserts no layout exception. The test failed before the fix with `A RenderFlex overflowed by 1016 pixels on the right.`
- **Verification:** `flutter analyze` 0 issues; `flutter test` 198/198 passing; debug APK built and installed with `-r` (user data preserved). Visual QA on `emulator-5554`: `exam-sheet-add-light.png`, `exam-subject-menu-light.png`, `exam-sheet-add-dark.png` and `exam-subject-menu-dark.png`; the long subject reads `Advanced molecular biology and neuroscienc…` and no overflow stripe appears.
- **Device state after the pass:** light appearance restored, existing 2 subjects / 50 materials / Cell Biology class intact. The cold-start SQLite lock remains separate and unresolved; `am force-stop` remains the recovery workaround.

### Audit session — 2026-10-21: repository-wide assessment, no remediation

- Deliverable: `docs/audits/STUDLI_FULL_AUDIT.md`, with 38 prioritized findings/limitations, line evidence, architecture/data-flow map, per-finding remediation and regression specifications, staged migration roadmap, security/performance assessment and dedicated coverage review. No application source, dependencies or migrations changed.
- Actual-code temporary diagnostics outside the repository confirmed merge restore loses exams/Classroom records, independent store settings overwrite unrelated foreground changes, and partial rich-text deletion loses surviving style. Pure Dart probes also confirmed non-progressing long-subject collision naming and encrypted-container framing validation gaps. Root causes are missing cross-feature persistence inventory, stale whole-map caches, incomplete ownership/date/identity contracts and weak failure-oriented integration coverage.
- Baseline and final gates: `flutter analyze` returned zero issues (15.3s initial; 127.2s final); `flutter test --coverage` and later exact `flutter test` each passed all 131 tests. Reported Dart line coverage: 6,893/13,193 = 52.2%. Three external diagnostic tests passed by asserting current defective behavior; they are evidence, not committed regression tests.
- Native gate: initial Gradle test failed with loopback connection error. Retrying with the existing `dev.ps1` Java temporary-directory options passed `:app:testDebugUnitTest`: 9 tests, zero failures/errors/skips; BUILD SUCCESSFUL in 4m29s. Release build/signing and physical profiling remain unverified.
- Screen inventory additions under `screenshots/full-audit-*.png`: Settings (file named library), Library after invalid widget note/import routes, unsaved canonical note editor, Schedule, and rendered scanned PDF page 3/6. Launched existing `Studli_QA` AVD on emulator-5554 without wipe; captured via device screencap + pull and visually inspected all six dark-mode stills. Invalid native quick-action URIs reproduced Library fallback; canonical note URI opened editor. No comprehensive visual/motion/accessibility approval implied.
- Preserved pre-existing deleted Fresh REF entries and four untracked audit recordings; did not restore/delete references or clean user changes. Device navigation may update normal opened/resume state; no user library content was intentionally edited.
- The Android core integration run and final scope verification, if completed subsequently, are recorded in the audit report completion addendum.
- Final Android core integration: `flutter test integration_test/app_test.dart -d emulator-5554 --no-pub --reporter expanded` passed its one comprehensive test (40s after fresh debug assembly/install): SQLite/import rejection, PDF extraction/rendering, image OCR, fuzzy search, backup/restore, warm resume, derived-index rebuild and wrong/correct protected-PDF password paths. Other integration files, real Google sync and unattended alarm delivery remain unverified. Original app APK was preserved outside the repository and restored after testing without clearing user data; full results and artifact limitations are in audit section 8.6.
- Verification side effect: Flutter integration deployment/teardown removed normal emulator package data; isolated in-test storage did not protect it. Reinstalling the preserved APK exposed onboarding. Pre-existing VM snapshot failed with renderer mismatch. Preserved post-test userdata outside repo (`D:\_ref\studli-full-audit-recovery`), then restored the existing library-only October 20 backup through normal UI: 6 subjects, 52 materials, 8 favorites, one timetable term/two classes. Captured/viewed `screenshots/full-audit-recovered-library.png`. This recovers archived content, not a guaranteed exact pre-test state: newer drafts/settings/excluded metadata remain unverified. Future integration deployments require a disposable AVD or full validated userdata backup. See audit section 8.7; do not infer emulator data was untouched from earlier reinstall notes.

## Full-audit remediation implementation — 2026-10-21

This is an implementation session for F01–F38 / WP0–WP9. Historical audit-only and visual-completion claims above are retained as history. The per-finding source/test map and remaining external verification limits live in `docs/audits/STUDLI_REMEDIATION_TRACKER.md`.

Persistence and ownership: schema v8 now explicitly owns exams, exam provenance, extraction outcomes and sync leases. Merge clones all durable local feature tables, preserves missing-file metadata and Classroom tombstones, and uses stable foreign identities to make repeated merges idempotent. Replace disconnects Classroom, clears account identity and tells the user to reconnect. Startup makes SHA-256/integrity-verified recovery database copies before upgrade; prior generations and unowned staging are retained conservatively. Legacy migrations inspect columns and propagate unexpected failures. Settings merge the current database value transactionally and increment revisions; caches update only after commit.

Concurrency and lifecycle: storage commands use a shared isolate lock plus a separate SQLite ownership transaction spanning connections/engines. Dart file locking was rejected because Android/Linux locks are process-scoped. Acquisition retries are nonblocking so sqflite can commit the competing owner. Generation fences reject stale writes. Relink commits binary identity, SHA/MD5, revision and extraction reset together without an intermediate material; failed commits retain prior bytes. Reader bindings, find results and native callbacks have identity/generation/query epochs. Import owns preflight synchronously and retains input until its producers finish. Shutdown joins indexer/sync work before closing owned resources.

Classroom: native authorization is operation-scoped with one token invalidation/retry, explicit reconnect and transport ownership. Hydration/run failures stay durable and visible. Membership refresh reconciles inaccessible/archived courses. Account epochs and course leases fence stale producers; disconnect/reset cannot resurrect permanent tombstones. Remap preserves original material and reconciles target copies idempotently. Remote changes report a preserved snapshot instead of silently overwriting annotations. Final review also fenced legacy MD5 cache writes by file identity/revision and remap copy commits by lease ownership.

Schedules/native/UI: overrides accept actual epoch days and validate occurrences; multi-day class writes are atomic; exam save/delete has operation ownership and visible recovery; minute wheels and CSV meridiem grammar agree with stored time. Durable no-network reminder replenishment maintains a bounded rolling horizon. Widget v2 consumes canonical dated occurrences, actual starred materials and live recent items; legacy time-only cancellations are excluded from dated projections to protect equal-start classes. Native/Dart actions share fixtures, old material links resolve directly, and publication serializes revisions and retries failed delivery. Extraction separates blank success from failure, keeps usable short text, records retry outcomes and owns native resources. Favorites filter before pagination. Note formatting uses a tested UTF-16 interval transform. Backup progress reports real phases. Repository responsibilities were extracted incrementally behind compatible facades.

Preservation: additional baseline screenshots were skipped at the user's direction. The normal Studli_QA AVD was stopped and four userdata/encryption image files were cloned externally with matching SHA-256 hashes before deployment. All four original hashes were rechecked unchanged after tests. Only disposable Studli_Remediation ran at emulator-5554. Existing Fresh REF deletions and audit history/media were present before this work and were left untouched. No publish, push, release or normal-library fixture reset was performed.

Screen inventory verified during remediation: timetable with real-date cancellation, ordinary Add exam editor, oldest note opened from a 65-material deep link, Library/Search/Favorites/navigation during runtime gestures, and existing PDF/OCR/password/search/backup journeys. Binary-safe emulator captures are under `screenshots/remediation-*.png` and were opened for inspection. `remediation-emulator-anr.png` and `remediation-motion-test-startup.png` are harness/system diagnostics, not successful app screen evidence. Motion is sampled over repeated flings, reverse interruption, modal exit and reduced-motion/dark/onboarding transitions; emulator debug timings cannot certify physical-device smoothness or a performance improvement.

Verification record (final application source): analysis reports zero issues (`build/diagnostics/analyze-verified.log`); full Flutter suite 197 passed (`flutter-test-verified.log`); host coverage 8,331/14,269 lines (58.39%; audit baseline 52.2%). Android Kotlin result files contain 15 tests, zero failures/errors; the final Gradle test gate passed with current native outputs. Fresh normal-entry Android debug APK built successfully using explicitly pinned JDK 17 and the dev.ps1 Java temp settings. APK SHA-256: `23BBA720510D21C494DD251CC3500213D2123BF6D2216461F00DBF3445EB21C3`; apksigner verified Android Debug, certificate SHA-256 `6734ab5ad2ed3a9a0b006919b6889fbf88f828625ea3ed65d599f46db34cc878`. This is a development artifact, not production signing certification. A verified copy is retained outside the repository under `D:/_ref/studli-remediation-20261021/studli-debug-verified-2305.apk`; any subsequent capture deployment preserves/restores these exact APK bytes. Temporary Flutter JDK selection is removed afterward; CI now pins its configured JDK explicitly.

Android integration evidence: `android-integration-final.log` passed the actual PDF/OCR/password/search/backup/resume journey and paused-indexer missing-file relink recovery. `device-remediation-verified.log` passed real-date cancellation, next-week preservation, exam/override restore, replace warning/cancel with 65 materials retained, oldest-note routing and actual native widget publication. `motion-remediation-final.log` passed and recorded 501 frame samples; earlier VM-service collection failure and outdated text assertion were corrected and retained in their diagnostic logs. The first extended restore UI run exposed and fixed the invalid 18px SketchIcon; account-epoch replacement and equal-start widget cancellation regressions also failed before their fixes. Emulator System UI ANR overlays are documented separately and cannot certify the screen beneath them.

Dedicated final review covered generation/account/lease/revision handoffs, transactional rollback, cross-feature backup ownership, shared native route/projection contracts, actual production controller lifecycle rather than unused surrogate tests, and coverage gaps. Final review additionally fenced a stale MD5 cache update and a remap commit, advanced the account epoch on replace, guarded connection commits, enabled explicit reconnect under the new epoch, and excluded legacy time-only exceptions from v2 projections. Prior generations and unowned staging remain retained for recovery; storage reclaim without established ownership is intentionally conservative.

External verification limits: real Google OAuth consent/revocation/expiry, unattended OEM/physical-device reminder delivery/reboot/permissions/timezone behavior, Android multi-engine process-kill stress, low-memory/large-PDF/socket profiling, full native dependency advisory review, hosted CI execution and production certificate verification were not passed or fabricated. The new CI workflow is implemented locally but has not been published or run remotely. No measured runtime performance improvement or complete physical-device motion certification is claimed. The tracker distinguishes implemented code, host/device verification, explicit product defaults and external verification blockers.
Visual closure: a warm-emulator repeat captured and opened `screenshots/remediation-replace-verified.png` through binary-safe native screencap/pull. The full reconnect warning and three actions fit without clipping. Earlier System UI ANR overlays remain diagnostics (`remediation-replace-system-ui-anr.png`, `remediation-old-note-system-ui-anr.png`); the launcher-only system-state image is also diagnostic. Additional baseline capture was not reinstated. The final capture repeat is recorded in `build/diagnostics/ui-recapture.log`.
Final closure: the warm cross-feature repeat passed and the clean replace warning was visually inspected. The verified normal APK was restored with matching SHA-256 after capture deployment. A forced final native-only test-task execution passed all 15 Kotlin tests with zero failures/errors (`build/diagnostics/native-tests-verified.log`, XML timestamps 23:10); the already verified Flutter compilation was excluded from that native-only rerun. Generated Android Kotlin session caches are ignored, not deleted. Final diff whitespace checks passed. Per-finding and work-package statuses, regression evidence, product defaults and external limits are complete in the remediation tracker.

## Session 40 — Google Classroom rebuild (22 October 2026)

The owner approved the GCR redesign and asked for proper backend/frontend implementation, student-perspective flow review and mock-only testing. Baseline capture remained skipped. Full review, approved contract and delivery/finding map are in docs/audits/GCR_REVIEW_2026-10-22.md, GCR_IMPLEMENTATION_PLAN.md and GCR_REBUILD_DELIVERY_2026-10-22.md.

Replaced the old GCR screens with the shared account/course hub, course selection, actual batch review, explicit Save, result, course material and Activity flows. Manual checks discover without downloading; automatic saving is a separate per-course preference. Added clear account identity/switch/reconnect/disconnect, course destinations/counts/checked times, archived/inaccessible states, source context/links/unsupported entries, individual retry/restore, Save new version/Keep current, saved versions with dates and durable history. Result screens discard stale review lists and provide Review problems. Library/Settings/onboarding and all courses linked to a subject reach the same system.

Backend root causes corrected: background authorization used an Activity-dependent authentication path; exports used original-editor size; disk estimates missed temporary/copy peaks; request bodies lacked cancellation; stale previews could publish outside their leases; old local identity could be reused for different bytes; destination changes committed before copies; and current remote metadata could replace saved snapshot metadata. Bound noninteractive authorization now verifies identity, transfers retain abort/timeout/size/hash checks, previews revalidate the approved revision, and lease/account fences protect commits. Additive schema v9 retains IDs/bookmarks/exclusions and adds account ownership, automatic preference, posts, occurrences, versions and Activity. Generation cloning includes the durable tables. Unknown legacy ownership requires explicit reselection. Interrupted jobs recover to reviewable state. Different downloaded bytes get a new material; only matching SHA repairs a missing old file under its existing identity.

Independent review found and prompted fixes for lease theft/status overwrite, stale preview publication, cancellation across courses, mapping commit order, legacy ownership, duplicate revision fingerprints and automatic-repair version history. Final independent code pass reported no remaining serious blocker. Full-suite verification exposed a v4 database without base Classroom tables: migration now creates base tables before hub columns, and the targeted migration test passed. Expanded widget navigation found notifications during route construction: initial course refresh/review now starts after the frame. Tests await real host IO with bounded pumping.

Verification: full Flutter suite passed 222/222 after the substantive rebuild, including the expanded Review/Save/partial-result/Done/Activity journey and 170% text navigation. Final polish verification is recorded below. Native :app:testDebugUnitTest passed all 15 tests, zero failures/errors. Both isolated mock APK and normal production-entry debug APK built successfully; aapt verified their distinct application IDs. The normal app was neither installed over nor reset. No claims of real Google consent, revocation or unattended native token success are based on mocks.

Emulator screen inventory: emulator-5554 at 1080x2400 physical / approximately 411x914 logical; light/dark home, course with source/error actions, choose courses, course search/keyboard, batch review, enlarged-text dark review, save progress, partial results and Activity. Screenshots were captured using on-device screencap plus adb pull and opened with image viewing tools. New captures are screenshots/gcr-*.png. Inspected wrapping, safe areas, scroll access, primary Save placement, failure recovery, source/old-version explanations and result-list removal. Some light final captures include a thin emulator/system edge outline; no app code introduces that outline. System font/night settings restored to 1.0/no. No custom motion/performance certification claimed from stills.

Remaining external check: owner will use the university account later, per explicit instruction. Real consent/university policy, real export permissions, native restart/revocation, unattended WorkManager authorization and Cloud signing/consent registration still need that check. Preserved unrelated working-tree changes and did not touch Fresh REF.
Final polish gates: flutter test --no-pub completed 222/222; flutter analyze --no-pub reported No issues found. The final result flow includes the direct Review problems action, and the full widget journey asserts it. Diff whitespace checks passed for the GCR change surface. Native debug unit XML confirms 3 contract + 12 logic tests, all passing. Production-entry debug APK build succeeded and aapt reported app.studylibrary.study_library; final mock installation was independently checked as app.studylibrary.study_library.gcrqa before installation.
Final emulator repeat: opened screenshots/gcr-course-final-light.png and gcr-result-final-light.png after installing the verified final mock APK. The result shows the direct Review problems action, optional automatic saving and safe-area Done button without stale file lists or clipping. The final result capture has no outer debug outline. The normal production-entry debug build was repeated after polish and succeeded (45.6 seconds); aapt again confirmed the normal package ID. Font/night settings were read back as 1.0/no.

## Session 41 — GitHub publication (22 October 2026)

Owner requested pushing the current app to GitHub, then explicitly canceled the APK request before any build began. Publishing the verified source, supporting earlier remediation, tests, configuration and audit documentation together preserves a complete compilable checkout. Reference-image deletions, unrelated local diagnostic captures/recordings and temporary UI dumps are excluded. Flutter analysis/full test gates are rerun before publication. No APK build or installation is performed in this publication session.
Publication gates: flutter analyze --no-pub reported zero issues; flutter test --no-pub passed all 222 tests. Staged diff whitespace checks passed. No deletions or APKs are included in the publication commit.

## Session 42 — Main navbar findings review (22 October 2026)

Owner requested a deep navbar review and findings before fixes, then explicitly skipped the app-engineering baseline capture step. Complete report: docs/audits/NAVBAR_REVIEW_2026-10-22.md. No application source, dependencies or platform configuration changed. Read the full navbar implementation, pager/recognizer, related shell/selection/focus/deep-link/restoration paths, shared frost callers, theme/icons and relevant tests.

Fourteen prioritized findings cover selection ownership leaking onto other tabs; selection-row overflow; half-cell drag-coordinate discontinuity; vertical escape still activating a tap; stale velocity on cancellation; frozen press state after cancellation; pointer replacement by a second finger; focus-only navbar hiding; RTL hit mapping; inconsistent inner/outer curve families and spacing; separately springing indicator position; badge status/contrast/semantics; keyboard activation; and reduced-motion badge handling. Source-derived geometry and motion risks are distinguished from reproduced defects. Proposed UX upgrades and regression requirements are in the report; no redesign approval or fix completion is implied.

Verification: flutter analyze reported No issues found (19.2s); exact flutter test passed all 222 tests (1m33s). Nine external diagnostic tests passed by asserting current defective behavior, including real-shell selection leakage and keyboard-hidden/focus-retained visibility. Evidence: D:/_ref/navbar-review-20261022/navbar_probe_test.dart and diagnostics.log. Reproductions include 7px movement yielding progress 0.581871, 160px vertical escape activating Favorites, canceled 30px scrub projecting Settings, held-cancel scale remaining 0.994, ordinary-width selection overflow (63px in shell, 78px isolated/count 12), 307px overflow at 320px/200% text, and RTL Favorites physical tap invoking Search. These are diagnostics, not committed fix regressions.

Screen inventory: no new emulator captures or recordings; baseline capture skipped. Emulator-5554 was connected, but no app installation/reset, fresh emulator visual/motion approval, native Back/IME verification or TalkBack test occurred. Host visual tests regenerated the five already-modified docs/studli-previews PNGs; these are host previews, not new device evidence. Preserved pre-existing reference deletions and unrelated working-tree artifacts; Fresh REF was not modified by this review. Application geometry and motion require emulator verification after implementation.

## Session 43 — Navbar review implementation (22 October 2026)

Implemented the findings in docs/audits/NAVBAR_REVIEW_2026-10-22.md against the running shell, with the original baseline capture still omitted at the owner's request. Selection is preserved when leaving the Library tab and scoped so Move / Star / Delete only render and hit-test on tab 0 (N01). The selection row now uses bounded action slots with an icon-only layout above 150% text (N02). Subject selection gained an explicit Done check control that clears the temporary mode while Sort / Manage / Add step aside; hardware Back and the previous escape path still clear selection.

Fixed navbar interaction and geometry: drag begins from the lens's current position with one coordinate model for painting, hit testing and scrubbing (N03); vertical / out-of-bounds release cancels the pending tap (N04); canceled scrubs discard velocity and settle at origin (N05); cancellation wakes and clears every press state (N06); the first pointer keeps gesture ownership (N07); the navbar hides only for a real keyboard inset while focused fields keep working under hardware Back dismissal (N08); RTL maps physical taps to the visible order (N09); the inner capsule derives from one nested-stadium contour (N10); indicator position follows shared pager progress exactly instead of adding a second spring (N11). Search failures now drive the attention dot separately from the busy badge (N12); destinations gained focus rings, ActivateIntent handling, semantics and stable keys (N13); badge entrance respects reduced motion (N14).

Verification: dart format applied; flutter analyze reported No issues found (17.9s); flutter test passed all 236 tests, including test/navbar_review_regression_test.dart with 14 new regressions covering selection scoping and preservation, scrub continuity from the lens, vertical cancel, canceled momentum and press state, second pointer, RTL, toolbar fit at 390/1x and 320/2x, keyboard focus versus real inset, failure semantics and reduced-motion badges. Emulator-5554 debug build installed and inspected: selection toolbar and Done at 411/1x and at 200% text, selection scoping across a native studli://app/settings deep link with preservation on return, keyboard hide/return on Search, dark-mode setting (app remains light), and 320-wide layout. Screenshots are in screenshots/navbar-review-*.png. No TalkBack or physical-device frame-rate test was performed.

## Session 44 — Copy discipline rule and app copy audit (22 October 2026)

Owner asked to codify a stricter "cut taglines, helper text and secondary labels; fix the layout instead" rule and then audit the whole app before any code changes. This session changed documentation only; no application source, test, dependency or platform configuration was edited.

- **Rule:** `AGENTS.md` now has section 2, "Copy Discipline: Signal Only", with definitions, default-to-deletion questions, layout-first replacements, the safety exception list, hard copy budgets, required research sources, and before/after verification at 320 dp and 1.3–2.0 text scale. `.cursorrules` gained a matching one-line gate. Sources used: Apple HIG Writing and Onboarding, Material 3 content design, NN/g aesthetic-minimalist/cognitive-load/progressive-disclosure guidance, and GOV.UK writing for user interfaces.
- **Audit, read-only:** reviewed all UI modules and features, plus live screens on emulator-5554. Counted 54 `subtitle:` usages, 16 `hintText:` usages, 2 `helperText:` usages, 20 "(optional)" mentions and 153 visible strings longer than 85 characters across 22 UI modules. The full prioritized findings and proposed layout fixes were delivered to the owner for approval; no screen was changed.
- **Live evidence:** `screenshots/copy-audit-current.png`, `copy-audit-library.png`, `copy-audit-search.png`, `copy-audit-favorites.png`, `copy-audit-subject.png`, `copy-audit-subject-menu.png`, `copy-audit-settings-top.png`, `copy-audit-timetable.png`, `copy-audit-class-add.png` and `copy-audit-backup.png`. Inspected pixels; confirmed one layout defect on the backup page where scrolling content sits under the floating CTA.
- **Verification:** `flutter analyze --no-pub` reported zero issues; `flutter test --no-pub` passed all 237 tests. No app-source remediation is implied until the owner approves the audit.

## Session 45 — Home screen widgets completion and code review (24 October 2026)

Resumed the owner's exported widget session and reviewed the previous implementation, including the complete tracked change surface and new layouts/catalog/tests. Preserved unrelated screenshots/docs and Fresh REF. The five Android widgets now have individual picker names, populated native previews, Settings → Home screen widgets and final-step onboarding discovery. Next Class and Favorites have compact/full renderers and compact empty states. Native View spacers were replaced with RemoteViews-compatible FrameLayouts; fixed book text colors preserve contrast across system themes. Background synchronization/scheduling was not changed. Android 12+ uses previewLayout; earlier versions keep the agreed app-icon fallback.

Independent review confirmed one defect: the compact class ring plus padding required 80dp despite advertising a 56dp minimum. Reduced the ring to 48dp with 4dp top/bottom padding. Runtime 2× text exposed countdown/time clipping; constrained weighted text slots and native autosizing now fit the host, with interior ring padding. Runtime 320dp/2× text also reproduced a clipped Favorites empty hint. Class/Favorites empties now use one clear action, Add classes / Add favorites, in compact and full layouts. Removed two unique helper strings from five XML placements (four active empty variants and the embedded Favorites fallback); no safety/privacy/accessibility copy was removed or retained as an exception. Five picker descriptions and the reading hint were tightened by the previous implementation; the two empty headings were rewritten during closure.

Added real Settings and final-onboarding navigation/back tests: catalog access preserves unfinished onboarding and selected subjects without completing setup. Extended the narrow catalog journey to 320×640dp at 2× text, asserting the last row is fully reachable. Added a compact minimum-height budget regression. Independent reviewer rechecked the revised native layout and found no inflation/constraint blocker. Corrected stale widget documentation, including actual class/exam routes, compact sizes, test counts, preview fallback and the previously unmeasured APK-overhead claim.

Verification: exact flutter analyze reported No issues found (17.3s); exact flutter test passed 252/252 (1m48s) after final copy/layout changes. Final :app:assembleDebug :app:testDebugUnitTest succeeded (36s); native JUnit XML confirms 12 logic + 3 contract tests, zero failures/errors. Earlier flutter build apk --debug --no-pub also succeeded. Installed the final Gradle APK on emulator-5554. XML parsing and git diff --check passed. Existing Gradle/Kotlin/SDK compatibility warnings remain warnings, not failed gates.

Screen inventory: binary-safe screencap/pull and actual pixel inspection of Settings entry, catalog at normal size and at 320dp/1.3× light plus 320dp/2× dark (top and scrolled bottom), live compact class/Favorites populated light/dark and 320dp/2×, and final empty Add classes/Add favorites at 320dp/2× light. Reviewed earlier widget_picker7/8/9 captures for all five named, populated picker previews. Evidence is screenshots/widget-review-*.png; earlier picker files remain intact. Long favorite titles ellipsize while retaining count. Temporary native snapshot fixtures tested rendering only, never changed the library database; original preferences were restored with matching SHA-256 and temporary device files removed. Display density/font/night restored to original 420 / 1.0 / yes. Onboarding/back behavior has host-widget evidence; no fresh-install reset was performed. Android 8–11 picker fallback and physical-device/OEM behavior were not run.

Additional preexisting finding: after Add classes opens TimetablePage, a subsequent Favorites library link changes the underlying tab without dismissing the timetable overlay. Confirmed in runtime and source; neither shared router nor shell was changed by this widget patch. Add favorites works after leaving the timetable. Shared navigation requires care around protected/unfinished forms; the owner was asked whether to include that separate fix. No blanket route popping was introduced.

## Session 46 — Widget tab navigation fix (24 October 2026)

Owner explicitly included the navigation fix identified during Session 45. Root cause: Library/Search/Favorites/Settings deep links selected the shell's underlying tab while TimetablePage or another root route stayed on top. Contract: only valid parsed tab-only links reveal the shell; ordinary covering routes may close, but existing save/confirmation/busy guards must remain authoritative. Detail links, tab-reselection behavior, saved data and background widget scheduling stay unchanged.

DeepLinkRouter now reads the covering route without popping it and dismisses through Navigator.maybePop, repeating only when the covering route actually became inactive. This handles multiple ordinary overlays without an observer/navigation redesign. If a protected screen remains active, a confirmation begins, or a route handles back internally, the request stops before selecting the hidden tab. Guarded requests are not queued or replayed later; the user can retry after resolving that screen. A dirty NoteEditor still executes its existing draft-saving leave flow. Flutter's maybePop returning true can mean a veto, so the implementation checks actual route progress instead of looping on the boolean. Verified against the installed SDK and official API: https://api.flutter.dev/flutter/widgets/NavigatorState/maybePop.html and https://api.flutter.dev/flutter/widgets/NavigatorState/popUntil.html.

Independent test/review pass added test/widget_navigation_test.dart. Baseline HEAD router produced six failures/two passes, confirming the reported defect and hidden-tab mutation under a guard. Exact implementation bytes were restored before builds. Final targeted run passed nine tests: actual TimetablePage → Library, all four tab destinations through two stacked routes, protected PopScope veto exactly once/no tab mutation, two invalid/foreign links leaving the screen untouched, and a real dirty NoteEditor draft saved before the 350ms autosave with no stale replay plus successful fresh retry. Independent implementation review found no blocker. No application copy changed in this follow-up: zero strings added/removed and no safety-copy exceptions.

Verification: exact flutter analyze reported zero issues (19.3s); exact flutter test passed all 261 tests (2m00s). flutter build apk --debug --no-pub succeeded (148.9s), then the final APK was installed with adb install -r on emulator-5554 without resetting data. Native source/resources were unchanged by this follow-up; Session 45's 15 passing native tests remain the native evidence. git diff --check passed. Existing plugin/Kotlin/SDK compatibility notices remained non-fatal build warnings.

Device journey: before image showed the timetable covering the shell; after installing, opened TimetablePage, pressed Home, tapped the actual Favorites widget, and visually confirmed Library and its selected navigation destination. Also exercised timetable → Search at 320dp/2× light and timetable → Library at 320dp/1.3× light, capturing with on-device screencap plus adb pull and viewing the pixels. Evidence: screenshots/widget-navigation-before.png, widget-navigation-timetable.png, widget-navigation-after-favorites.png, widget-navigation-320-200-search.png and widget-navigation-320-130-library.png. This verifies destination behavior; it is not a physical-device motion/performance certification. The search screen retains its existing large-text ellipsizing and scrollable empty content; no search layout changed. Protected-note behavior has real host-widget/database coverage rather than a device draft mutation. Display settings restored to original font1.0, density420, nightyes. Unrelated changes and Fresh REF preserved. Session 45's pending navigation decision/finding is resolved by this session.

## Session 47 — GitHub publication (24 October 2026)

Owner requested pushing the completed home-screen widget and navigation work to GitHub. Publication includes the reviewed source, native layouts/previews, icon, three regression-test files, widget documentation, session state, and twelve selected verification screenshots. Existing local diagnostic dumps/recordings and unrelated untracked artifacts remain local; Fresh REF was not changed. No APK or signing credential is staged. Current branch is main, tracking origin/main at https://github.com/wolfie2007/studli.git; fetch confirmed no branch divergence before committing.

Publication gates: exact flutter analyze reported zero issues (14.8s); exact flutter test passed all 261 tests (1m35s). Staged whitespace checks passed. No application changes, additional build or new device-data mutation were needed for publication; Sessions 45–46 hold build/native/device evidence. User authorized direct publication of the completed work to the existing remote branch.

## Session 48 — Custom icon family and ribbon refinement (24 October 2026)

Owner approved implementing the full icon review, explicitly excluding Phosphor. The family now contains 59 custom SVG assets, including dedicated motion, lighter effects, haptics, person, Classroom, share, edit, move, refresh, undo, offline, copy and list-format symbols. Removed unused selected Add. Calendar dates now remain visible inside an outlined calendar; selected Search keeps an open, heavier lens; PDF lettering has more clearance; page-direction arrows sit inside a page. Row favorites draw at 20dp while preserving 48dp targets. Material feature icons and legacy move/refresh fallbacks now use the shared family. Logical chevrons mirror in RTL; dropdown-down and external arrows remain directional constants. No icon-pack dependency was added.

Root causes: unrelated actions reused marker/check/text/arrow glyphs; filled calendar dots were painted over a same-color body; native widgets maintained different geometry; the logo lower seam, triangular wedge, narrow tail and tiny highlight produced an abrupt junction. The ribbon now has one continuous outline, a broad tail and shallow centered cut. Book page lines were simplified; painted JSON, SVGs, adaptive foreground and legacy launcher PNGs derive from shared brand data. Notification and themed launcher use separate simplified solid S silhouettes with appropriate padding. Native widget book/search/edit/check/plus resources derive from the same paths as Flutter. About uses the actual shared mark instead of an older illustration.

A real 320dp/1.3x inspection exposed a preexisting settings-row squeeze: the trailing value left insufficient width for the primary label. Values now stack beneath labels below 320dp of row space, with start alignment. The new regression covers 320dp at 1.3x and 2x. Independent review also identified the Copy-question pencil and unmirrored logical chevrons; both were corrected. No application wording or safety copy was cut (0 copy strings removed); two formatting glyphs were replaced by list icons with existing semantic labels retained.

Verification: exact flutter analyze returned 0 issues (17.3s); exact full flutter test passed 262/262 (1m43s). Targeted widget-discovery/settings tests passed 5/5. Icon mapping/button rendering and legacy launcher rendering passed 3/3; the 59-icon contact-sheet renderer passed. Debug APK built successfully and was installed on emulator-5554 without resetting data. The initial Gradle loopback failure was resolved using the existing dev.ps1 JAVA_TOOL_OPTIONS temporary-directory settings. Final git diff --check passed. No schema or dependency change.

Visual inventory: viewed every icon in regenerated native-size and enlarged contact sheets; inspected emulator Settings top/details in light/dark, Search selected state, About mark, Android App info adaptive launcher, and narrow Settings at 320dp/1.3x and 2x, including the corrected stacked value. Host-rendered note formatting and narrow subject/settings previews were also inspected. Binary captures use on-device screencap plus adb pull, under screenshots/icons-before-* and screenshots/icons-after-*. Contact sheets remain in studli-icons/. The themed launcher and notification resources compile, but were not exercised across alternate launchers or as a delivered notification. Native widget icons share verified geometry; all widget live states were not re-added during this pass. No motion-performance claim is made. Original emulator density420/font1.0/system theme restored; no library content was created or removed. Fresh REF and unrelated untracked artifacts remain intact. No separate audit document was created.

## Session 49 — Backend and Android runtime repair (24 October 2026)

**Scope:** the repair pass for the 2026-10-24 backend/runtime review (BA01–BA15). The review itself was read-only; this session implements and verifies the fixes. A previous agent started the repair and stopped mid-verification, so its unfinished analysis findings, two test-harness defects and a stale integration assertion were completed here. No UI screen, copy or interaction was redesigned.

- **BA01 (headless plugin):** `study_library/platform` was Activity-only, so WorkManager's application-context engine had no `freeSpace` and no `timetableReminders`; automatic saving failed at its first disk check and alarm plans were never replenished. Context-safe work moved to a local plugin, `packages/studli_runtime`, which registers `studli/runtime` on every engine; `StudliApplication` hosts `freeSpace` and `timetableReminders` (disk space and `ClassReminder.sync` on a worker thread), while dialogs, pickers and notification permission stay in `MainActivity`. Dart now calls `studli/runtime` for exactly those two methods.
- **BA02:** a known size above 250 MiB is rejected from metadata before any request (`RemoteAttachment.exceedsSizeLimit`), recorded as permanently unavailable rather than failed, and never retried; the streaming byte cap remains for unknown or misreported sizes.
- **BA03/BA04:** `lib/core/storage_retention.dart` adds process-owned leases (pid plus `/proc` start time) and startup reclamation under the coordinator: abandoned job temporaries, unreferenced generations, unknown names as caller-owned; rollback generation and live leases are pinned. Relinked bytes are retired only when no other engine still holds the generation, so an open reader never loses its file and an interrupted relink keeps the previous copy.
- **BA05:** `IncomingRetention.clean` receives the persisted share queue and never expires a staged file that is still pending, so a seven-day-old share still imports.
- **BA06:** the complete encrypted-container work runs in a worker isolate (`lib/core/backup_crypto.dart`), and export stages an immutable snapshot under storage ownership, then releases the lock before archive, verification and encryption, so writers and background engines are not blocked by a large backup.
- **BA07/BA08/BA09:** `SearchEngine.search` takes an `isCanceled` callback and throws `SearchCanceled` between term expansion, SQL, ranking and text reads; the search page serializes one database search, skips superseded queued queries and stops on background. Reader Find is suspended when the app leaves `resumed`, resumes the active query, and rejects stale page batches. `indexOpened` now uses the same single extraction slot as the queue, so a reader cannot run a parallel extraction alongside it.
- **BA10–BA13:** native reminders persist the start-time snooze independently of the lead alarm and reconcile it through refresh, reboot and timezone changes; the backup reminder stores its due date and re-arms that same deadline at boot, advancing only on delivery; delivered alerts compute wording from the real remaining time and are dropped once the class has ended; notification status reads channel importance (`classes-v2`), not only the app-wide switch, and the UI routes to channel settings.
- **BA14:** `classroom.topics.readonly` is in the consent scope list, so topic names requested by `topics.list` are authorised.
- **BA15:** the background pass has a six-minute budget, three-course batches and a durable per-course checkpoint, yielding before the OS stop and resuming the page and batch next run.

**Corrections made in this continuation (previous agent's unfinished tail):**
- Five analyzer findings: an unnecessary `dart:async` import in `integration_test/backend_runtime_test.dart`, two brace-less `if` statements in `lib/ui/search_page.dart`, one in `lib/core/indexer.dart`, and a redundant `!` in `lib/features/classroom_sync/google_classroom_clients.dart`.
- `test/background_resource_lifecycle_test.dart` mounted `SearchPage` without a `Material` ancestor and jumped `resumed`→`paused`, which `AppLifecycleListener` asserts against; it now uses a `Scaffold` and the real `inactive`/`hidden`/`paused` transition (and the reverse on resume).
- `integration_test/app_test.dart` asserted exactly one `PDF password` text, but the dialog title and the field label now share that name; it asserts one dialog instead.

**Verification (all observed, exit 0):**
- `flutter analyze`: **No issues found** (`build/backend-repair-analyze.log`).
- `flutter test`: **286 passed** (`build/backend-audit-flutter-test.log`). New coverage: `test/storage_retention_test.dart` (lease, abandoned job, relink retirement), `test/backup_worker_regression_test.dart` (worker crypto, cancellation, writable after snapshot), `test/background_resource_lifecycle_test.dart` (search serialization/cancel, reader Find suspension, shared extraction slot), `test/classroom_background_budget_test.dart` (oversized pre-check, page resume, deadline).
- Native `:app:testDebugUnitTest`: **BUILD SUCCESSFUL**, 19 tests (4 new `ReminderRegressionTest`: snooze survives refresh, delayed alert wording, reboot keeps backup cadence, pending incoming files never expire), zero failures/errors (`build/backend-audit-native-test.log`, `build/app/test-results/testDebugUnitTest/`).
- **Real headless engine:** `integration_test/backend_runtime_test.dart` passed on the disposable `Studli_Backend_Fix` AVD (emulator-5556, API 35, no window, temp data partition): a WorkManager task opened its own store, read free space through `studli/runtime`, and scheduled reminders through the same channel (`build/diagnostics/backend-repair/headless-runtime-test.log`).
- **Foreground journey:** `integration_test/app_test.dart` passed on the same AVD — SQLite import/rejection, PDF extraction and rendering, image OCR, fuzzy search, backup/restore, locked-PDF password flow and warm resume (`build/diagnostics/backend-repair/foreground-core-test.log`). This also shows the plugin did not break the Activity engine.

**Not verified here / remaining:** real Google consent, revocation and managed-account policy; Doze, OEM battery policy, reboot and exact-alarm revocation on physical hardware; a channel-blocked or deliberately late alarm on a device; physical-device memory, CPU, wakeup and frame measurements; native OCR/extraction deadlines (a hung native call can still block the serial queue); metadata `Future.timeout` still does not cancel the underlying request; the twelve-hour timetable task and the Classroom periodic task still register when there is no scheduled work; and a full Gradle/PDFium advisory scan. Those are external or advisory, not claims of failure. The normal `Studli_QA` AVD was not started, installed over or reset; only `Studli_Backend_Fix` ran.

## Classroom Office-to-PDF investigation (2026-10-25)

Research/planning only; production code, OAuth configuration, dependencies and screens unchanged. Loaded `.opencode/skills/app-engineering/SKILL.md` supplied by the owner.

- Confirmed cause: `RemoteAttachment.supported` excludes Word/PowerPoint; `ClassroomDiffEngine` places them in unsupported; `GoogleDriveGateway.download` exports only native Google Docs/Slides; OAuth requests `drive.readonly`. Existing Classroom test explicitly expects DOCX to be unsupported.
- Google Drive API distinction: `files.get?alt=media` downloads original Office bytes; `files.export` exports native Workspace files. Office import via `files.create` with a Google Docs/Slides target MIME type is documented. Source: https://developers.google.com/workspace/drive/api/guides/manage-uploads and https://developers.google.com/workspace/drive/api/guides/manage-downloads .
- Recommended proof first: download and validate the Office source, import a private temporary native document in the student's Drive, export/validate PDF, save through existing library import, then remove only the tracked app-created temporary resource. Evaluate incremental `drive.file` consent for app-created files alongside existing read-only source access; never request full Drive write access by default. Persist cleanup ownership to recover after cancellation/process death.
- Integration traps: current importer compares output length and MD5 against source metadata. Conversion requires separate original checksum/size and PDF integrity/hash; retain original file identity/version for updates and deduplication. Normalize PDF filenames, revisit known-size estimates/storage budgets, and preserve existing snapshots/annotations.
- Proposed UX: current save action handles PDF, Docs/Slides and Office files; compact conversion progress; cached PDF opens offline. Conversion failure offers retry and original/source access. Respect download/copy restrictions. PDF is a static reading copy; preserve access to the original presentation.
- Release proof: real personal and school Google accounts, representative PPTX/DOCX with equations/fonts/diagrams, large exports, denied consent, blocked downloads, interrupted transfers, cancellation/restart cleanup, repeated sync, teacher edits and annotation preservation. Standard `files.export` has a 10 MB output limit; investigate supported long-running `files.download` export separately rather than assuming it resolves every large-deck case. A hosted renderer is a later alternative only if the Google route fails the acceptance corpus; it introduces hosting and data-handling obligations.
- Screen inventory: unchanged; 0 visible strings removed, no new survivor copy. Emulator visual QA is not applicable to this research-only session; conversion itself is not implemented or device-verified.
- Verification: repository-mandated `flutter analyze` and full `flutter test` launched; final results follow below.
- Final verification: `flutter analyze` exited 0 with no issues (194.7 seconds); full `flutter test` exited 0, 297/297 passed. These baseline checks do not establish real OAuth or Office conversion behavior.

### Office conversion follow-up: size and workload (2026-10-25)

- Clarification: automatic conversion is feasible as a multi-step Google operation. Classroom exposes attachment references; Drive performs conversion/export. There is no documented direct Office-blob-to-PDF export in the standard export endpoint.
- Refined proof order: test server-side copy-and-convert first. Official Drive v2 `files.copy` documents `convert=true`: https://developers.google.com/workspace/drive/api/reference/rest/v2/files/copy . This may avoid downloading/reuploading source Office bytes; actual source access with the narrow scope combination, school copy restrictions, private destination ownership/permissions, formatting and cleanup require live-account proof. Do not claim production readiness or assume v3 copy conversion from this v2 documentation.
- App impact estimate, not measured: existing HTTP/Google integration can orchestrate conversion without bundling an Office renderer; expect a small code-only APK increase, to be established by comparable release builds. Conversion CPU runs on Google; phone still pays network, PDF validation/rendering and existing indexing/OCR costs. Stream transfers and bound concurrency; no file-sized in-memory buffering required.
- Network example: a 20 MB Office source yielding a 5 MB PDF would transfer approximately 5 MB plus API metadata in a working server-copy route; the download/import fallback would transfer approximately 45 MB (20 down + 20 up + 5 down), excluding retries/overhead. Retained local storage is the resulting PDF plus existing indexing/thumbnail data; fallback temporarily holds the Office source as well. Conversion needs network once; saved reading remains offline.
- No implementation or screen changes; 0 visible strings removed. Size/RAM/latency figures are not benchmarked. Required baseline analyzer/full test rerun results follow.
- Follow-up verification: `flutter analyze` exited 0, no issues (187.3 seconds); full `flutter test` exited 0, 297/297 passed. No conversion, release-size or device-resource benchmark was performed.

## Server-side Office conversion implementation plan (2026-10-25)

Owner authorized server-side Google conversion only, explicitly rejecting download/re-upload. Scope: PPTX/DOCX enter the current Classroom Save flow; copy/convert via documented Drive v2, export the temporary native document with existing v3 PDF streaming, delete only app-created copies, and recover stale copies after interruption. Keep original IDs/checksums for version tracking while validating and hashing PDF bytes separately. Add narrow `drive.file` consent to existing account-bound authorization; no full Drive write scope, Office renderer, dependency, schema change or upload fallback. Preserve old PDFs/annotations and current UI layout. Acceptance: request-level tests forbid original Office-byte downloads/uploads; cover both types, copy/export errors, cancellation, stale cleanup and existing PDF/native behavior; SQLite integration covers import, repeat sync and teacher edits; run analyzer/full suite/build, independent review and emulator QA. Baseline targeted suite: 21 passed. New regression tests failed before implementation (Office unsupported and original-byte GET observed). `emulator-5554` started; initial capture is launcher, not evidence of a Classroom flow. Live Google conversion remains unverified until exercised with an authorized account.

### Office conversion closeout (2026-10-25)

- Final `flutter analyze`: exit 0, no issues (13.1 seconds). Final full `flutter test`: exit 0, 317/317 passed (2:12). Request-level suite: 14 passed, including shared lazy consent/client disposal and no broader authorization for PDF saves. An overlapping earlier focused Flutter run hit the Windows sqlite3.dll build-artifact lock; it was rerun successfully after the other host suite completed. No assertion was weakened.
- Android normal fixture journey: `flutter drive --no-pub --driver tool/audits/office_conversion_driver.dart --target integration_test/office_conversion_qa_test.dart -d emulator-5554 --dart-define=OFFICE_QA_LABEL=normal`, exit 0. Review, save result, saved course entries and the actual one-page PDF reader were captured/inspected. Driver reports include tearDownAll as a second passing event, not a second journey.
- Android 320 dp / 2.0 text fixture journey: same driver with `OFFICE_QA_LABEL=320-200`, `OFFICE_QA_SCALE=2.0`, Android size 840x1960 at 420 dpi and system font scale 2.0, exit 0. Inspected review header, scrolled PPTX/DOCX rows with PDF labels, successful save, course and responsive reader controls. The harness was corrected to scroll lazily built file/result rows into view; earlier narrow failures were offscreen-finder assumptions, not suppressed layout exceptions. Buttons remain usable and both PDFs save/open. Existing long automatic-save labels wrap heavily at the extreme scale; no unrelated redesign was made.
- Screenshots inspected: `screenshots/office-conversion/office-normal-{review,saved,course,reader}.png` and `office-320-200-{review,review-files,saved,course,reader}.png`. Native binary ADB baseline/current captures use shell screencap plus pull, never PowerShell stdout redirection. No bounding-box halo around the rendered PDF; current reader controls use existing responsive layout. Normal package data was not used by the fixture; failed fixture runs remain confined to the temporary QA package.
- Copy accounting: 0 whole visible string roles deleted; one redundant explanation sentence and two repeated size-status fragments were cut in the two-Office-file fixture while replacing their row output labels with `PDF`. Size-unknown state survives for storage/data decisions, the existing connection/saved-file notice survives for transfer/data-loss consequences, and the new one-sentence consent error survives to make permission recovery actionable.
- Google service proof remains pending: actual consent, server copy/export and teacher-file formatting require a live authorized account. No live service success, release-size delta, RAM/CPU benchmark or universal Office-format fidelity is claimed. Standard Google PDF export still has its 10 MB output limit. The normal APK build/install result follows below.
- Normal `flutter build apk --debug --no-pub` succeeded (70.5 seconds); updated normal-package APK installed with `adb install -r` successfully. Verified normal app launches. `pm list packages study` confirms only the normal package remains; explicit QA uninstall returned not-installed/internal-error after Flutter had already removed it. Display restored to 1080x2400, 420 dpi, font scale 1.0. APK: `build/app/outputs/flutter-apk/app-debug.apk` (233,651,476 bytes; debug/universal size, not a measured feature delta). No release signing or publishing performed.













### Session 63 verification closeout (2026-10-25)

- Final `flutter analyze --no-pub`: exit 0, no issues, 18.7 seconds. Final full `flutter test --no-pub --reporter expanded`: exit 0, 343/343 passed, 2:19. All 26 added tests passed along with the existing library, reader, notes, search, backup/restore, Classroom, timetable, widget, motion and accessibility suites. Default pub-enabled checks stalled before analysis after environment interruption; final checks reused the unchanged Pub lockfile with `--no-pub`. Earlier failed runs exposed stale old Search semantics, test MediaQuery dimensions, native asset contention when Android/host builds overlapped, and a PDF test-clock/load deadlock; these were fixed or rerun sequentially without weakening assertions. Scanner result test now loads a real tiny PDF through PDFium and verifies canceled save, failed share and canceled replacement retain its receipt/file; it does not establish ML Kit output quality.
- Native `:app:testDebugUnitTest`: BUILD SUCCESSFUL, 5m17s; XML reports 23 tests, 0 failures/errors (ScanFiles 4, reminders 4, widget contract 3, widget logic 12). Tests cover PDF/ZIP/image MIME, streamed copy ownership and interrupted/corrupt output boundaries. Native preparation now leaves the themed Flutter preparation state visible under a translucent result-owner Activity, with Android 13+ Back dispatch as well as legacy Back. Final `flutter build apk --debug --no-pub`: succeeded, 107.2 seconds, using the documented JDK 17 selection and temporary-directory workaround. Existing Gradle/plugin deprecation warnings remain. Final universal debug APK: 269,263,035 bytes; this is not a release-download measurement or comparable release delta.
- Owner rejected the initial crossed drafting-tools navbar mark. Replaced it with dedicated outline/filled toolbox assets, matched to the existing 24px navigation icon system. Verified actual active toolbox on emulator-5554 in light mode at normal size and 320dp/1.3x. The new APK was installed with `adb install -r`; no integration test deployment, package removal or fixture-reset script ran on the normal AVD. `Fresh REF` and unrelated owner work were preserved.
- Pixel inspection on emulator-5554: existing Library/nav baseline; Tools dark normal and 320dp/2x; named roulette setup/result at 320dp/2x; unchanged result after background/resume; scanner entry and native acquisition screens at 320dp/2x; new secondary search route, keyboard and Back to Library in light mode; final Tools/nav light normal and 320dp/1.3x. Screenshots use shell screencap plus pull in `screenshots/tools/`. Tools names wrap cleanly at large text, touch targets stay generous, motifs have no rectangular halos, and the navigation pill retains its existing surface and gesture implementation. The roulette recording `screenshots/tools/roulette.mp4` exists, but continuous normal-speed playback was not successfully inspected; motion quality is not certified.
- Real ML Kit launch reached Google component acquisition. The first screen reported no internet; after enabling network and retrying, acquisition reported “Something went wrong” despite Android reporting a validated Wi-Fi network. This verifies an actual native acquisition failure/cancel path, not a working scan. No real automatic crop, handwriting/diagram fidelity, multi-page SDK editing, watermark-free generated PDF, external-reader open, real URI grants/save/share picker completion, or Activity/process-death recovery was proven on-device. No plain-camera substitute or fixture scan was presented as real SDK success. The game correctly blacks ADB captures through FLAG_SECURE; desktop capture repeatedly failed with an outside-monitor crop error even after resizing/relaunching the emulator, so game pixel/motion QA remains unverified. Deterministic game widget tests cover private semantics, lifecycle hiding, handoffs, names, exit guard, count bounds, next round and privacy failure.
- Copy accounting against the original app: 1 navigation label slot removed (`Search` from the pill); `Favorites` destination/title renamed `Favourites`. No existing safety instruction was removed. New Tools root has only three names; no subtitles or promotional copy. Safety/operational survivors: roulette lock/join/result state and named-input validation; game private-player warning, imposter/discussion instructions and end-round confirmation; scanner first-use component-download disclosure, optional faint-handwriting/filter guidance, preparation/error recovery and discard/replace confirmation. Redundant scanner heading/category subtitle were cut during implementation; handwriting guidance moved to optional Scan options.
- Size status: signed release baseline/delta unmeasured because production signing credentials are absent; no signing safeguard bypassed. Play-services component download/storage is outside Studli and unmeasured. User-generated PDF storage is separate, varies per scan, and was not measured because acquisition failed. No searchable OCR layer, RAM/battery/performance benchmark, or zero-regression guarantee is claimed.

- Additional actual emulator checks: four private role reveals/handoffs, background/resume hiding, discussion, explicit result, private next round and guarded exit all passed through Android UI actions (no secret values logged; screenshots/tools/game-device-journey.log). This is functional/semantics evidence, not a substitute for game pixel or normal-speed motion inspection. Final filled/outline toolbox states were inspected in dark mode; Tools selection survived force-stop/relaunch. Emulator restored to 1080x2400, 420dpi, font scale 1.0, system night mode yes (2), airplane mode 1 and Wi-Fi 0. The normal app remains usable on Tools.










## Widget adding — 2026-10-30

- Settings → Home screen widgets and onboarding → See widgets continue to open the five-widget inventory. Previously its rows were informational and could not add widgets. Each row now requests the matching Android launcher add prompt; unsupported or rejected requests show the manual home-screen route. Android and the launcher retain control of placement and profile policy.
- Removed one visible instruction string from the widget screen. The fallback message remains to explain recovery when the launcher cannot accept a request.
- Verification: `flutter analyze` passed with no issues; `flutter test` passed 354 tests, including widget route, provider mapping, fallback, and narrow large-text layout. Device/visual QA was not performed at the user's request.
- Android verification: `flutter build apk --debug` and a separate `gradlew --no-daemon :app:compileDebugKotlin` attempt both failed before compilation with `java.io.IOException: Unable to establish loopback connection`; native compilation and launcher behavior remain unverified.


## Reader, indexing, lists and navigation review — 2026-10-30

- PDF reader retains vertical continuous reading and now requests Flutter clamping scroll physics with a draggable, page-labelled pdfrx thumb for multipage vertical documents. Thumb stops inertia, invalidates pending page gestures, fits scaled page numbers and exposes page adjustments to accessibility. Horizontal reading remains separate. Actual phone gesture feel and thumb placement require user QA.
- Indexer now retains a kick received while its run is winding down, preventing a queue wake-up from being lost. Indexing remains foreground/lifecycle dependent; a stuck real document or a week-long badge has not been reproduced, and this fix does not establish its cause.
- Material-list indexing refreshes are coalesced and obsolete futures cannot start file verification for a newer load. No database schema changed.
- Independent GPT 6.1 SOL medium review rated navbar provisionally 8/10 from source. It identified endpoint clipping, stale drag velocity, shared reselect pulse and different velocity handling for page swipes. The first three received targeted changes; page-swipe velocity remains a known polish issue. Review of the patch identified a scaled-text thumb issue, corrected with fitted text.
- Startup reviewed: storage ownership can wait up to two minutes and recovery performs disk verification, but the reported indefinite logo on Tecno Camon 30 Android 16 was not reproduced and remains unresolved. No startup recovery data handling was weakened.
- Tests: pre-change focused startup/reader/indexing suite passed; post-change focused suite passed 41 tests; full `flutter test` passed 354 tests before the final thumb sizing adjustment; final `flutter analyze` passed with no issues. A follow-up targeted suite could not start because Windows held `build/native_assets/windows/sqlite3.dll` open. Device and visual QA were not performed at the user's request. No visible strings were removed; the page number and accessibility label communicate position.


## Startup storage ownership — 2026-10-30

- Foreground bootstrap now limits storage-ownership acquisition to eight seconds across in-process and SQLite coordination. A timeout offers retry; a queued timeout cannot run later. The timeout measures elapsed time, and does not interrupt an operation after it acquires ownership. Other storage operations retain their prior wait policy.
- If another startup operation remains pending for 12 seconds, the logo is replaced with an opening/recovery message; the original attempt continues, and no overlapping retry is started. A completed failure offers retry. This does not prove all native stalls are fixed.
- Legacy orphan-search cleanup runs after the library is available under the storage lock. Recovery copy verification, expired trash cleanup, generation reclamation and reader leases remain protected during startup. Keeping reclamation before the new lease avoids leaking retired files or deleting files held by active readers.
- Verification: `flutter analyze` passed with no issues; full `flutter test` passed 357 tests before the final monotonic timeout adjustment; afterward the focused startup, storage coordination and retention tests passed 7 tests, including timed-out same-process and cross-isolate ownership. Android device/visual QA remains assigned to the user; no screen captures. Copy: zero visible strings removed; busy and delayed-opening messages are recovery information needed when launch fails or stalls.

## Library geometry, Classroom actions, back gesture and sound — 2026-10-30

- Library inventory: the connected Classroom entry is now an accessible header icon rather than a separate row; Continue is shorter and guards against an obsolete lookup restoring a dismissed card. The Library subject shelf and timetable remain in place. One visible string was removed (the Classroom row label); its icon retains the Google Classroom accessibility label.
- Classroom and linked-subject actions use a compact local button theme with 48 dp minimum targets; no app-wide button restyling.
- Android predictive in-app Back now follows progress horizontally to the right, retaining cancellation, commit and reduced-motion behavior. Back-to-home remains controlled by Android.
- Selective haptics remain on meaningful picker/game actions and the reminder lead choice; error feedback uses a short system impact. Routine tab taps stay quiet. Android and the user haptics setting can suppress feedback.
- Added short synthesized spinner and time-wheel sounds, played only for user interactions, with SoundPool and Android sound-effects/ringer settings; spinner completion is silent on background. Replaced the existing class-reminder sound asset without resetting the notification channel or a user-selected sound. Audio quality, behavior, playback and timing were not assessed on a device.
- Verification: `flutter analyze` passed; full `flutter test` passed 362 tests before the final continue-card race guard; focused continue-card race test passed afterward. Focused tests also covered predictive Back progress/cancel/commit, 320 dp large text, Classroom, wheel sound routing and background behavior. Android debug build and Gradle Kotlin compilation were blocked by `java.io.IOException: Unable to establish loopback connection` (including IPv4 and short-temp retries); native audio code is not build-verified. Visual/device QA was explicitly assigned to the user; no screenshots captured.
