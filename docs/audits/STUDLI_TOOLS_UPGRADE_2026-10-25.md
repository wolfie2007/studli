# Tools upgrade — 2026-10-25

Implementation complete; Android visual/motion verification remains deferred at the owner's request. This is not a claim of final visual approval or a numerical quality score.

The owner approved expanding the flows after the deep review. The prior baseline and emulator steps remain waived. No ADB command, installation, camera capture, device-state change, dependency addition or schema migration was performed. Existing unrelated work and `Fresh REF` were preserved.

## Delivered behavior

### Bill Roulette

- A touch-first layout with stable status geometry, immediate contact markers, visible lock progress and an explicit gesture instruction. Removing/cancelling/dragging out a finger restarts eligibility; an escaped contact must lift and join again.
- Up to 12 simultaneous contacts get bounded stable seat numbers. Departed seats can be reused. Completed contact positions are normalized so a resize retains their relative arrangement.
- The random draw still happens once, using an immutable participant snapshot and production `Random.secure()`. A decelerating integer path reaches the already chosen payer before completion. Backgrounding completes presentation of the existing draw rather than choosing again. Reduced motion keeps the same result.
- Names accept 2–24 entries, each at most 32 graphemes, with a bounded paste length and multiline validation. Only the selection stage rebuilds on animation ticks; the bounded roster stays outside the animation builder. Long transient names truncate with full text semantics; final names remain readable.
- One result presentation replaces the repeated winner heading/card text. Duplicate names retain seat disambiguation; Draw again and switching modes preserve the editable names.

### Scan to PDF

- A capture entry, real contextual help/actions, typed receipt validation, unique timestamp-based default names, and renameable titles persisted with the native scan receipt. A typed `.pdf` extension is normalized so it is not duplicated on export. Invalid filename characters/empty names are rejected inline; Unicode names remain supported.
- Save to subject uses the library's verified import/copy path. Repeated saves reuse a matching PDF in the destination; a different subject gets its own durable library copy. Removing/replacing the scanner's retained file cannot remove saved library content. Existing library duplicate titles are preserved; saving the same PDF is not an implicit rename of an existing material.
- The document has priority in the preview. Shadows are explicitly disabled. Identity is a compact, accessible title action plus page count/size; full titles can be edited through Rename. Export controls adapt and scroll at enlarged text. Short landscape uses a control rail beside the preview.
- Operation-specific states distinguish lookup, scanning, export, filing, discard and naming. Back is available during receipt lookup. Recovery clears its own resolved failure without erasing an unrelated export error.
- Replace/discard reserve the action before opening a confirmation and check the expected receipt again afterward. A cancelled/failed capture keeps the previous scan. Save/share failure and cancellation leave the PDF available.
- Preview retry forces a real pdfrx reload. A temporary listener owns the document across async completion if the viewer is replaced or the page closes; stale reload errors do not overwrite a different preview.
- Native capture retains BASE_WITH_FILTER behavior. Copy/validation and receipt commits remain off Android's main thread. A shared serial worker plus generation checks prevents a retired owner from publishing after a newer owner's receipt. One Back callback replaces duplicate registrations. Receipt reads/writes are synchronized, and title persistence rolls back the in-memory preference value on commit failure.

### Imposter Game

- Visible player seats, direct per-seat editing/focus, a separate bounded count control, category selection and a reachable Start action. Names/count/category setup is reused without persisting secret roles.
- Privacy initialization shows readiness/failure and supports retry; no role can be revealed until secure-window protection succeeds.
- A private handoff shows seat progress and an explicit Hide & pass action. Duplicate names include seat identity. Outgoing secrets are removed immediately from widgets/semantics; no outgoing cross-fade exposes the previous player's role.
- Discussion rotates the starting seat across rounds. The group chooses a suspect, can return to discussion, and deliberately reveals whether the imposter was caught or escaped. This is a group accusation, not a secret per-player ballot system.
- Results include the actual imposter and word, with replay/setup actions. Each stage/player/reveal starts with fresh scroll state so the next identity/result cannot inherit a hidden heading from a scrolled prior stage.
- The authored word pool doubles from 48 to 96 words. Eight recent words are avoided within the session, with a safe pack-exhaustion fallback and immediate-repeat prevention.

### Tools hub

Scan has a wide document entry, with two illustrated game entries below. Narrow/enlarged-text layouts give titles their full width rather than squeezing them alongside artwork. All three existing tool identities and root navigation behavior remain available; the shell/navigation architecture is unchanged.

## Review closure

| Original finding | Resolution | Evidence boundary |
| --- | --- | --- |
| E1: default PDF shadow | `pageDropShadow: null` | Widget configuration assertion and rendered page edges |
| E2: stale recovery/discard errors | Operation-scoped error handling and successful-discard clearing | Failure → successful recovery regression; source review of discard |
| E3: stacked destructive confirmations | Reservation before await, expected-receipt check | Two overlapping replacement calls yield one dialog and no capture on cancel |
| E4: escaped fingers eligible | Boundary removal and restarted lock | 320 dp / 2× pointer escape and stable field-position regression |
| E5: duplicate Imposter identities | Seat disambiguation through handoff, accusation and result | Full duplicate-seat journey |
| E6: unbounded named rendering | 24-entry/32-grapheme limits; only selection stage ticks | Oversized paste rejected; final roster row never constructed |
| E7: native finalization on main | Worker-owned commit and serialized owner generations | Independent source review, Android compile; fault/recreation runtime still deferred |
| E8: duplicate Back callbacks | Single cancellation callback | Source review and Android build; gesture runtime still deferred |

Independent review also found and corrected new field-position shifts, seat-number growth, a final-frame winner snap, cached retry behavior, title/header crowding, async PDF ownership and mismatched progress semantics. Desktop renders exposed broken hub words, a cramped setup heading and inherited game scroll positions; those were corrected and re-rendered.

## Copy accounting

Six visible text/control roles were eliminated, counted by role rather than by every generated repetition:

1. Roulette's duplicate Use names instead action.
2. Roulette's instructional placeholder (the seeded multiline list demonstrates the input format; validation remains).
3. The second named-winner announcement (winner and payer now share one presentation).
4. Imposter's separate Player names setup button (each visible player opens the editor directly).
5. The standalone Imposter result eyebrow (outcome and identified player provide the structure).
6. Scan's textual Close button (the shared sheet supplies the accessible close control).

Other copy was tightened or relocated, not counted as deleted: gesture instruction, explicit Hide & pass, concise discussion rule, first-use download information, operation status and the real Scan help/actions names. New accusation/rename/save actions describe their behavior directly.

Safety/usability survivors: first-use download disclosure (network/recovery expectations); handwriting filter advice (avoid losing faint details); discard/replace consequence (data loss); private-viewer warning and unknown-word role explanation (prevent a spoiled round); clue rule (prevent accidental word disclosure); privacy readiness/failure/retry (security); operation/progress status (changing state); validation/export/recovery errors (next action); accessibility labels and live announcements. No marketing tagline was added.

## Verification and screen inventory

Final health results are recorded in the closeout below. Tests distinguish mocked platform behavior from actual SQLite/library copying. Native unit tests cover scanner file ownership, copy failure cleanup, title validation and export MIME, not camera UI or Activity recreation.

Desktop rendering harness: `tool/audits/tools_upgrade_preview_test.dart`. It loads real Satoshi/Cabinet fonts, exercises the flows, writes PNGs under `build/tools-upgrade/previews/`, and asserts no framework exception. Twelve states across five configurations produce 60 renders:

- 390×844 light / 1.0×;
- 390×844 dark / 1.0×;
- 320×700 light / 1.3×;
- 320×700 dark / 2.0×;
- 640×360 light / 2.0×.

States: hub; Roulette fingers entry, names entry and named payer; Scan entry and retained PDF preview; Imposter setup, handoff, role, discussion, suspect choice and result. Content below a viewport remains in a scroll surface; a still image is not proof of scroll reachability. The harness also taps through offscreen actions with controlled scrolling.

The scanner preview uses a generated fixture PDF, not camera output. These are desktop Flutter renders with mocked platform calls, not Android screenshots; secure-window behavior and native dialogs are not certified by them. No native Google scanner screens, watermark/edge-detection fidelity, live Play-services acquisition, normal-speed motion recording, physical-device profiling or storage/process-fault injection was performed.

## Closeout

Final serialized verification:

- `flutter test test/tools_upgrade_test.dart test/tools_games_test.dart test/scan_tool_test.dart tool/audits/tools_upgrade_preview_test.dart`: **27 passed**, exit 0 (15s). This includes 26 behavior checks plus the multi-state desktop rendering journey.
- `flutter analyze`: **0 issues**, exit 0 (15.9s).
- `flutter test`: full suite **352 passed**, exit 0 (2:00).
- `android/gradlew.bat :app:testDebugUnitTest :app:assembleDebug --no-daemon`: **24 native tests passed**, build successful (3:01), including 5 scanner-file/title/MIME tests. A subsequent debug assembly also succeeded (2:35). No APK installation or emulator action occurred. Final suspect-heading copy was subsequently tightened and checked by Flutter tests/renders.
- Six distinct visible text/control roles removed; all safety/accessibility survivors and reasons are listed above.
- An overlapping intermediate test launch hit a Windows `sqlite3.dll` lock. It was not counted as a pass; the final sequential commands above completed successfully. The full suite emitted its existing SVG `metadata` diagnostic and still exited 0. Native Gradle emitted existing toolchain/plugin deprecation warnings and completed successfully.

Logs: `build/tools-upgrade/serial-targeted.log`, `serial-analyze.log`, `serial-full.log`, `native-build.log`, `final-apk.log`. An additional raster-settling render pass passed **1/1**, exit 0 (19s), recorded in `final-render.log`; the final dark PDF preview's actual text/page was inspected after raster completion. Source formatting and relevant whitespace checks were clean. No runtime/performance claim is inferred from those checks.

Diagnostic logs, pre-edit feature snapshots and the generated PDF stay under `build/tools-upgrade/`. The original review's defect-presence probes have been superseded by desired-behavior regressions in `test/tools_upgrade_test.dart`; preserving assertions that require broken behavior would be incorrect.
