# Tools review — 2026-10-25

Status: review complete; upgrades not implemented in this review phase.

Follow-up: the owner approved expanded flows, subsequently implemented in [the Tools upgrade record](STUDLI_TOOLS_UPGRADE_2026-10-25.md). Findings/line numbers below describe the pre-upgrade snapshot. The historical observational probes were replaced by desired-behavior regressions in `test/tools_upgrade_test.dart`; their original reproduction log remains under `build/tools-review/`.

The owner requested a deep review before rebuilding all three tools, explicitly waived the skill's baseline step, and said emulator access was not needed. No emulator/ADB commands, installation, device-state changes or baseline runs were performed. End-of-review repository health checks are recorded below. No production source was changed.

## Overall finding

Keep the three concepts. Rebuild their execution around the activity people came to perform. The existing implementation mostly places ordinary controls above/below a large container: a touch box for Roulette, a document motif for Scan, and a role box for Imposter. It does not adequately design anticipation, handoff, completion, or recovery. More decorative animation would leave these problems intact.

There are eight concrete engineering findings, plus a set of interaction/product shortcomings below. Three defects were reproduced with diagnostic widget probes. Findings established only from source are identified as such; no new on-device visual or motion approval is claimed. An independent source reviewer checked the same feature boundaries and corroborated the eight engineering findings.

## Read coverage and evidence

Every line of all six files in `lib/features/tools/` was read, including declarations, comments, branches, painters and disposal paths: **1,606 lines / 54,269 bytes**.

| File | Lines | Scope |
| --- | ---: | --- |
| `bill_roulette_page.dart` | 467 | Input, timers, selection, lifecycle, names, rendering and touch motif |
| `imposter_game_page.dart` | 498 | Setup, persistence, privacy, handoff, discussion, result and painters |
| `imposter_logic.dart` | 100 | All 48 words, category selection, role allocation and repeat prevention |
| `roulette_logic.dart` | 18 | Immutable participant snapshot and random selection |
| `scan_page.dart` | 371 | Recovery, capture, discard/replace, export, preview and motif |
| `tools_page.dart` | 152 | All entries, navigation and all three marks |

Also read: all of `ScanActivity.kt`, `ScanStore.kt`, `ScanFiles.kt`, `ScanFilesTest.kt`, `tools_games_test.dart`, `scan_tool_test.dart` and `destination_migration_test.dart`; relevant MainActivity result/bridge/lifecycle/picker/export code, Android manifest/SDK declaration, PlatformBridge APIs, library-shell destination wiring, stable destination model, deep-link call sites, shared theme/layout/sheet/press/motion implementation, reader PDF configuration, manifest/package versions, and existing state/research records. Comments were treated as claims and checked against executable behavior. Surrounding files were traced for the feature paths, not claimed as exhaustively audited in unrelated areas.

Existing image artifacts inspected, without touching the emulator:

- `screenshots/tools/toolbox-light.png`: oversized equal rows, substantial unused space, small icon-only bottom navigation. This is historical evidence; not a fresh capture.
- `screenshots/tools/roulette-dark-320-200.png`: instructions dominate the top, followed by a large passive box; a duplicate names-mode action competes with the mode control. Lower action is partly outside the captured viewport; this alone does not prove unreachable content.
- `screenshots/tools/roulette-names-320-200.png`: a large multiline text area and generic button give no sense of the upcoming shared activity.
- `screenshots/tools/scan-entry-320-200.png`: the motif and long first-use disclosure dominate a nearly empty page. The disclosure has a real purpose, but its placement/length need work.

No Imposter screenshot approval: secure capture is intentional. No fresh screenshot, temporal motion inspection, performance measurement or native camera-quality test was performed.

## Concrete engineering findings

All are P2 except the redundant Back callback (P3). There is no established P0/P1 data-loss or security incident in this review.

### E1 — Scan preview reintroduces the prohibited page shadow

`scan_page.dart:230–232` sets only `backgroundColor`. Installed pdfrx 2.6.5 sets `pageDropShadow` to black54 with blur 4, spread 2 and offset (2,2) in `pdf_viewer_params.dart:54`. This is an actual rendering configuration, not an inference from comments. The existing reader explicitly sets `pageDropShadow: null` at `reader_page.dart:1118`.

Repair: disable the shadow explicitly; share the intended paper/page-gap treatment with the reader without importing its entire toolbar. Verify actual scanned pages against both themes. The shadow is source-confirmed; no fresh preview pixels were inspected.

### E2 — Successful scan recovery keeps stale errors and recovery actions

`scan_page.dart:51–70`: successful `recover()` changes `result` and `busy`, but leaves `error` and `errorCode` intact. `discard()` success at line 159 also leaves them intact. An old services error can survive a successful recovery, keeping an unrelated Update Play services button visible.

Reproduced: make the first `latestScan` call fail with a services error, resume the app, then return success/null from the second call. The old error and update action remain. The same success branch handles a real recovered receipt.

Repair: define operation-specific recovery/error state and clear resolved errors when the corresponding operation succeeds. Test failed recovery → successful recovery and failed export → discard/capture separately; indiscriminately clearing every error on every resume can hide a still-relevant export failure.

### E3 — Scan confirmations allow multiple dialogs before the busy guard engages

`scan_page.dart:98` and line 154 await `confirmDiscard()` before setting `busy`. Two invocations before the route transition blocks input can push multiple dialogs. The game already has a separate `_confirming` guard; Scan does not.

Repair: reserve the operation before awaiting a confirmation, release the reservation on cancel/failure, and validate the current receipt again before destructive work. Add rapid invocation and cancelled-confirmation tests. This is a source-confirmed reentrancy window, not a reproduced device gesture.

### E4 — A finger dragged outside Roulette remains eligible

`bill_roulette_page.dart:303–309` accepts pointer coordinates outside the field. The marker is clamped at lines 362–369, but eligibility is not. The timer can lock and choose the out-of-bounds pointer.

Reproduced with two pointers: move one beyond the field's right edge, wait two seconds, and the app still locks two participants.

Repair: use an explicit interaction boundary; leaving the field removes/suspends eligibility and resets the visible countdown. Define re-entry behavior. Keep the drawn marker attached to the actual eligible contact rather than using edge clamping as a state fix.

### E5 — Duplicate Imposter names produce an ambiguous reveal

`imposter_game_page.dart:117–129` accepts duplicate names. Handoff at line 317 and result at line 415 render only the supplied name. Two players named Sam receive the same visible identity, including the final imposter reveal. Unlike Roulette, this flow has no duplicate disambiguation.

Repair: retain stable seat identity and show its number alongside duplicate names. Do not reject real people sharing a name or silently rename their input. Test duplicate names through every handoff and final result.

### E6 — Named Roulette has unbounded per-frame rendering work

`bill_roulette_page.dart:104–109` imposes no participant count or name-length limit. Its AnimatedBuilder at lines 221–279 rebuilds all rows in an eager Column on every tick. A short pasted list works; a large pasted group multiplies layout/build work throughout selection.

Reproduced: 150 newline-separated entries are accepted, and the final row exists immediately in the widget tree, before scrolling. This proves eager construction, not measured jank/FPS.

Repair: decide an intentional group limit, validate long/pasted input, and keep participant content outside the per-frame animation builder. Prefer a bounded selection stage with a lazy roster; never make animation rebuild the entire list. Preserve fair selection and duplicate disambiguation.

### E7 — Scanner finalization performs synchronous storage work on Android's UI thread

`ScanActivity.kt:130–133` calls `ScanStore.retain()` inside `runOnUiThread`. `ScanStore.kt:20–37` reads/cleans a directory, synchronously commits preferences, and deletes files. This blocks the transition back when storage is slow. Most copying/PDF validation is already on the worker, so the final UI-thread work is avoidable.

Repair: serialize retention and ownership/lifecycle decisions together off the UI thread, then publish the result on main. Do not simply move the commit and leave an Activity-destruction race behind. Test owner recreation, old-owner completion, failed receipt commit and preservation of the prior scan. Actual stall duration is unmeasured.

### E8 — Scanner registers Android Back twice

`ScanActivity.kt:32–41` registers two callbacks at the same priority with equivalent cancellation behavior. This creates two maintenance paths for one operation.

Repair: keep a single registration calling `cancelPreparation()`. Preserve the deliberate restriction on cancellation while a returned PDF is being retained. No claim that the current duplication alone causes a crash.

## Interaction and product findings

These are design judgments grounded in actual control/state paths. They are not all correctness bugs or newly observed pixel defects.

| Area | Current experience and cause | Upgrade direction |
| --- | --- | --- |
| Tools hub | Three minimum-132-dp rows with the same title/chevron structure; no visual sense of each activity. | A compact, deliberately composed hub with recognizable interactive objects; keep labels and avoid marketing subtitles. Do not make Scan harder to discover by guessing usage frequency. |
| Roulette joining | Two-second lock is invisible; joining/leaving silently restarts it. | Visible count and per-contact readiness/progress. The field should communicate collecting → locking → selection → payer. |
| Roulette selection | Highlight uses `floor(value * count * 3) % count`, then jumps to the random winner at completion. No trajectory lands on that winner. | Preselect once, then animate a finite path ending on that selection; reduced motion presents the same state/result promptly. |
| Roulette feedback | Every finger is a near-identical numbered disc; the result is another text/button panel below the field. | Stable contact identity, a clear winning contact, and a coherent in-place result. Use number/shape as well as color. |
| Roulette layout | Arbitrary 52%-height box clamped to 260–460 dp competes with copy and controls. The whole page scrolls around a gesture-owning area. | Make the touch surface the principal usable area; fit mode/state controls around it, with a deliberate compact/large-text layout. |
| Roulette mode choice | Fingers/Names chips plus a separate Use names instead action repeat one decision. | One clear mode control. Named mode must remain accessible without a multi-touch gesture. |
| Roulette names | Seeded newline text is an editor first, with no distinct roster/setup experience. | A compact editable roster, sensible defaults, deliberate input bounds and clear duplicate identity. Preserve fast paste/batch entry if it is useful. |
| Scan entry | Static motif plus disclosure consumes a page before native capture. | A purposeful capture entry with one primary action; show first-use download information contextually and concisely. |
| Scan identity | Every save/share is named `Scan.pdf`; the bytes receipt is unused. | Renameable document identity, unique default filename, page count and compact size where useful. No mandatory naming step before capture. |
| Scan preview | Page count, two full-width export buttons, New scan, errors and progress share a dock capped at 55% of the whole screen height. | Give the document priority. Stable, adaptive export controls; secondary actions in a real menu; test keyboard/text scale/short height. |
| Scan information | Scan options opens one handwriting tip and has no options. | Remove the misleading entry or turn it into an accurately named help surface. Preserve a relevant handwriting warning where it can prevent damage. |
| Scan state | One `busy` flag covers initial lookup, capture, export and discard; `preparing` remains true through the entire native flow. Back is blocked during all busy operations. | Explicit operation phases and safe navigation rules; do not display Preparing scanner when actually retaining/exporting a result. Device-test cancellation and recovery. |
| Scan errors | Unsupported/download/services failures have mostly the same retry surface; a viewer load failure uses default PDF-package presentation. | Distinct actionable recovery, including preview-read failure. Avoid endless retry for permanently unsupported hardware; retain usable scan/export paths. |
| Imposter setup | Count, name button and generic category chips are loosely stacked. No visible roster before play. | A compact player table/seat arrangement with inline naming and category selection; keep immediate default-player play. |
| Imposter handoff | Hide role also advances the player; the label does not describe its navigation effect. | Explicit Hide & pass, or separate concealment from passing. Always remove secrets immediately; never animate outgoing secret text under the next player. |
| Imposter privacy readiness | Start round is disabled while native privacy initialization is pending, without a readiness/loading state. Failure requires reopening. | Visible concise readiness/error state and an explicit retry that cannot expose a role before protection succeeds. |
| Imposter discussion | A seal, instructions and Reveal result; no structure for starting clues or choosing an accusation. | Preserve a quick offline discussion flow. A starting seat and optional accusation/vote are product decisions; don't silently add a timer or force a rigid game format. |
| Imposter replay | Only 48 words across four categories; only immediate repetition is excluded. Category is not saved with the other setup. | Improve pack depth and recent-word avoidance; persist intended setup consistently. Content quality and unfamiliar/local words need intentional curation. |

## Recommended design contract

All three should retain Studli's paper/ink, Cabinet/Satoshi typography, restrained accent, hand-drawn details and shared press/haptic rules. Reject generic gradient dashboards, decorative badges, and three unrelated visual systems.

1. **Roulette becomes a shared tabletop interaction.** Fingers are the content. Contacts appear immediately, a visible lock sequence responds to joins/exits, selection resolves on the chosen contact, and the winner stays identifiable after fingers lift. Named mode offers the same clarity without requiring simultaneous touch. Reset starts a genuinely new draw; lifecycle interruption never redraws an existing result.
2. **Scan becomes a document workflow.** Capture → inspect → name when needed → save/share. The native SDK keeps capture/crop/filter ownership; Studli owns coherent preparation, identity, preview, output and recovery. A custom camera is not a small styling patch: Google documents that the viewfinder/preview UI comes from its SDK with limited configuration. [Google scanner integration](https://developers.google.com/ml-kit/vision/doc-scanner/android).
3. **Imposter becomes a deliberate pass-and-play flow.** Setup has visible player identity; handoff makes the current viewer and pass action unambiguous; discussion has a clear next action; result and replay form a complete ending. Secure window protection, lifecycle concealment, immediate semantics removal and deliberate reveal remain essential.

The owner has been asked one consequential scope question: preserve current feature scope while rebuilding execution, or also expand flows where supported (for example accusations/voting and Save to subject). Review and repair identification do not depend on that answer. Broad user-facing implementation waits for the scope answer under the invoked skill's intent-clarification rule; this is not an approval request for already-authorized routine repairs.

### Work sequence after scope is resolved

1. Fix E1–E8 with behavior-level regressions; replace diagnostic defect assertions with desired-behavior tests.
2. Establish compact tool-specific layout/state components, without app-wide theme or navigation rewrites.
3. Rebuild Roulette contact/countdown/result and bounded names flow.
4. Rebuild Scan preparation/recovery/preview/output identity and adaptive dock around the native SDK.
5. Rebuild Imposter setup/handoff/result; add any agreed game resolution behavior.
6. Independently review the diff, run required full checks, then perform rendered and temporal QA when emulator work is resumed. No 9.9/10 claim based on tests alone.

## Verification contract for the upgrade

- Roulette: joins/leaves/re-entry, pointer cancellation, out-of-bounds movement, rapid mode changes, resizes before/after lock, lifecycle interruption, reduced motion, duplicate/long/pasted names, deterministic fairness and winner trajectory. No performance improvement claim without measurements.
- Scan: failed lookup → success, first-use SDK acquisition, unsupported/services recovery, cancel, rapid confirmation taps, replacement cancellation/failure, export cancellation/failure, rename validation, preview load failure, receipt commit failure, owner recreation and original retained PDF survival.
- Imposter: 3/12-player boundaries, duplicate names, long names, keyboard/name editing, readiness failure/retry, every handoff, immediate secret removal from pixels/semantics, lifecycle loss, Back confirmation, replay and fresh-word rules.
- Each screen: light/dark, 320 dp, 1.0/1.3/2.0 text, short/landscape viewport, scroll reachability, safe areas, keyboard, touch targets and screen-reader actions. Flutter explicitly recommends testing large scale factors, understandable semantics and 48×48 targets. [Flutter accessibility checklist](https://docs.flutter.dev/ui/accessibility).
- Copy: remove redundant mode/help text and misleading options wording; keep only concise state, validation, first-use network implications, destructive consequences, recovery and accessibility semantics. This review removes **0 visible strings** because production UI is unchanged. Actual cuts and safety survivors must be counted after implementation.

## Evidence and limitations

`tool/audits/tools_review_probe_test.dart` contains three explicitly observational diagnostic probes, outside the normal `test/` suite. All three reproduced current bad behavior: stale recovery errors; escaped pointer eligibility; 150 eagerly built named participants. Passing these probes means the defects are present, not repaired. Log: `build/tools-review/probes.log`.

End-of-review health checks (not a pre-work baseline): `flutter analyze` exit 0, no issues (18.0s); full `flutter test` exit 0, **343 passed** (2:04). The suite printed an SVG `metadata` loader diagnostic but completed successfully. `dart format --output=none --set-exit-if-changed tool/audits/tools_review_probe_test.dart` exit 0, no formatting changes. Analyzer/full-suite logs: `build/tools-review/analyze.log` and `build/tools-review/full-tests.log`. No native Gradle tests/build were run in this source-review phase.

The existing tests exercise useful logic/privacy/cancellation paths but leave the findings above uncovered. A green suite is compatible with these defects. Native capture, Google component acquisition, output fidelity, on-device performance, new screenshots and motion quality remain unverified in this review. Historical project-state claims do not override that boundary.

No schema/dependency/permission changes, no production UI edits, no deletion of owner files, and no changes to `Fresh REF`.
