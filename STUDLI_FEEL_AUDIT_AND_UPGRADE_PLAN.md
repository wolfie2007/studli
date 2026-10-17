# Studli — Motion, Feel & UX Audit + World-Class Upgrade Plan

**Date:** 2026-10-16
**Toolchain audited:** Flutter **3.47.7** stable / Dart 3.13.5 (verified on this machine), Android-first (no `ios/` directory exists in the repo yet — all iOS notes below are forward-looking).
**Session constraint (honored):** This was a **read-only audit**. The only file created/edited in this session is this document. No application code, tests, `PROJECT_STATE.md`, or assets were touched. Another agent is concurrently working on the timetable feature in the same working tree (uncommitted changes to `library_shell.dart`, `settings.dart`, `design.dart`, `app_icon.dart`, `MainActivity.kt`, `AndroidManifest.xml`, `backup_service.dart`, `library_store.dart`, `platform_bridge.dart`, `lib/features/timetable/`, `test/timetable_test.dart`). Nothing here was read as "final" where it interleaves with that work; collision warnings are included in §6.
**Verification honesty:** All findings below are code-verified (exact `file:line` evidence) and research-backed (sources in §5). **No device profiling or screenshots were produced this session** — deliberately, to avoid interfering with the other agent's emulator use. Every motion-quality claim about *feel* is therefore a hypothesis with a stated measurement plan (§6.4); the code-level causes are proven.

---

## 0. TL;DR Verdict

Studli's motion **vocabulary** is already top-decile for a Flutter app: a single token system, correct `easeOut` cubic (`.23,1,.32,1` — literally Emil Kowalski's recommended curve), pointer-down press feedback (zero-latency response), a container-morph route, a finger-scrubbed nav pill with velocity projection, delayed loaders, and reduced-motion plumbing. Sessions 10–19 did genuinely good work.

What still keeps it from "world's best feel" is **not** the animation library — it is a small set of **execution gaps in exactly the places users touch most**, plus three platform-level smoothness risks. Ranked by impact:

| # | Gap | Why it matters |
|---|-----|----------------|
| 1 | Android manifest lacks `android:appCategory` and the app never verifies it actually runs at panel Hz | OEM "game optimizers" (Xiaomi/Samsung/etc.) can silently hard-lock 120Hz phones to 60Hz (`flutter/flutter#192600`, `#160952`). The single highest-leverage fix for "buttery 120Hz" is platform-level, not animation code. |
| 2 | Import hashing + file re-hash + PDF probing run **synchronously on the UI isolate** (`import_page.dart:64`, `library_store.dart` copy verify) | Up to 250 MB of SHA-256 per file on the UI thread = guaranteed frame drops during the exact moment the app should feel engineering-grade. |
| 3 | Reader chrome toggle animates `AnimatedPadding` around the **pdfrx viewer** for 200 ms + opacities the whole viewer | Per-frame relayout/raster of the most expensive widget in the app, every time chrome shows/hides — the most likely "jit" the user feels in reading. |
| 4 | Haptics: note-checklist checks fire **two** haptics (`motion.dart:529` + `:689`); Android mapping is legacy `VIRTUAL_KEY/KEYBOARD_TAP/LONG_PRESS`; no success/selection moments | Haptics are the cheapest "premium" signal; the current Android quality ceiling is below what the device can do (VibrationEffect Composition, `haptic_feedback` 0.8.0). |
| 5 | iOS "Reduce Motion" is not honored (Flutter exposes it only via `AccessibilityFeatures.reduceMotion`, which `MediaQuery.disableAnimations` does **not** read) and three competing reduce-motion helpers exist | Accessibility correctness + the app's whole reduced-motion investment silently fails on iOS and partially on Android. |
| 6 | Several "theater"/latency items: backup progress bar is a `Timer.periodic` animation unrelated to real export work (`backup_pages.dart:49`); favorites removal holds a fake 360 ms delay; reorder awaits the DB before visually settling; subject open may wait on a fresh `subjects()` query | Breaks the "no dead time, honest feedback" contract that the Linear/Things benchmark implies. |
| 7 | Query/rebuild churn: `IndexProgressPage` re-queries up to 100 000 rows per progress tick; `StoragePage` and Settings totals re-issue futures in `build`; `AllSubjectsPage`/`SubjectSelector` recreate `store.subjects()` every keystroke; search results are one `Column` of eagerly built cards each doing a `resolvePages` DB query | Visible text jumps (settings currently blanks totals briefly) and build spikes in the three most-used data surfaces. |

Everything in the table is fixable within the existing architecture. **No rebuild-from-scratch is warranted** — the foundation (motion tokens, springs, frost, container morph, nav) is sound and worth preserving. The plan in §6 sequences: **P0 platform + UI-thread correctness, P1 smoothness in reading/import/scroll, P2 feel craft (haptics/springs/latency), P3 polish + accessibility.**

---

## 1. Method & Evidence

1. Full code read of the motion system and chrome: `lib/ui/motion.dart` (1 880 lines), `lib/ui/nav_bar.dart`, `lib/ui/design.dart`, `lib/ui/opening.dart`, `lib/main.dart`, `AndroidManifest.xml`, `MainActivity.kt`, `pubspec.yaml`.
2. Line-referenced deep reads (via explorer agents, spot-verified by me) of `library_shell.dart`, `book_shelf.dart`, `subject_book.dart`, `material_row.dart`, `subject_forms.dart`, `reader_page.dart`, `motion_image_viewer.dart`, `import_page.dart`, `note_editor.dart`, `search_page.dart`, `settings_page.dart`, `onboarding.dart`, `tea_cup.dart`, `backup_pages.dart`, and the in-flight timetable UI.
3. Web research (live, Oct 2026) on: Emil Kowalski's principles, Apple fluid-interface sessions & iOS 26 Liquid Glass, Things 3 / Linear craft, Flutter 3.4x rendering & 120Hz behavior, Impeller state, haptics APIs (Android Composition, `haptic_feedback`), predictive back, edge-to-edge, M3 motion/sheets, and UX/perceived-performance research. Full citations in §5.
4. Local SDK verification of API existence (not claims from memory): `SpringDescription.withDurationAndBounce` (`physics/spring_simulation.dart:58–139`), `Easing` (`material/motion.dart:161`), `TransitionRoute.allowSnapshotting` default `true` (`widgets/routes.dart:171`), `BottomSheetThemeData.showDragHandle` honored (`material/bottom_sheet.dart:362–363`).

Not performed (honest gaps): no `flutter analyze`/`flutter test` run (the other agent's in-progress files would poison results; and this session changes nothing), no profile-mode timeline, no Hz measurement, no screenshots.

---

## 2. What Already Meets the Bar (Keep — Do Not Regress)

These are deliberate, correct, benchmark-grade decisions. Any upgrade must preserve them.

1. **One motion vocabulary.** `Motion.instant/fast/base/slow/exit/chrome/container*` (`motion.dart:12–33`) with an exact Emil-style `easeOut = Cubic(.23, 1, .32, 1)` (`motion.dart:42`; identical to `Curves.easeOutQuint`, and to Emil's `--ease-out` token). Durations already sit in the researched bands (press ~100 ms, menus 250/150, modals 250→300 in / 220 out, sheets 250/150).
2. **Zero-latency press response.** `PressScale` reacts on **pointer-down** via `Listener` with a non-overshooting 700/56 spring (`motion.dart:276–289`, `:304–325`), releases on >10 dp intent drift, and honors reduced motion. This is exactly WWDC18's "respond on touch-down" principle.
3. **Interruptible pager + nav.** `MotionPager` is driven by one unbounded controller; nav drag scrubs it 1:1, release projects with velocity (`motion.dart:1644–1694`; `nav_bar.dart:383–446`), shared `PagerLock` handshake, one-page cross-tab exchange for far jumps (`motion.dart:1778–1799`). Rubber-band formula `0.55`-style (`motion.dart:89–90`) matches Apple's sample constant.
4. **ContainerRoute morph** with reveal/conceal ramps (`0.35`/`0.12`), RepaintBoundary around destination, lite-tier fade fallback, fully pop-driven so predictive back and interrupts work (`motion.dart:1130–1234`).
5. **The frost recipe** (`nav_bar.dart:124–182`): squircle clip, σ20 blur, paper-tinted fill, hairline rim, lite tier drops blur+shadow. The kit is coherent and cheap to extend.
6. **The tab bar** is genuinely crafted: indicator spring on `progress`, velocity stretch clamped `.18`, retap pulse, per-cell semantics, in-place morph to selection actions, keyboard-aware placement, bottom dissolve fade (`nav_bar.dart:245–657`, `library_shell.dart` chrome registry).
7. **Feedback restraint.** Deferred loaders (`motion.dart:812–845`), static highlight marker instead of per-keystroke sweep (`motion.dart:468–508`), live scrub/retap only (no decorative tab haptics per MRP-1 decisions), snackbar undo with a countdown (`motion.dart:173–200`), one frost surface, status quo interactions.
8. **Reduced-motion infrastructure exists** — injected at root (`main.dart:200–205`), threaded through `Motion.reduced/time`, `MotionScope.lite/haptics`, per-widget fallbacks (Reveal snap, Hero disable, `MotionPager` instant jump). The missing piece is coverage, not architecture.
9. **69 tests green at last recorded session** (PROJECT_STATE §Session 20) including motion regression tests — a safety net for this plan.

---

## 3. Findings (ranked, with evidence)

Priority legend: **P0** = platform/compliance/correctness; **P1** = perceived smoothness; **P2** = feel craft; **P3** = polish.

### F1 — P0 — Android frame-rate reality: no `appCategory`, no Hz verification, no ARR vote

**Evidence.** `AndroidManifest.xml` has `enableOnBackInvokedCallback="true"` (good) but **no `android:appCategory`** and no refresh-rate preference anywhere; `MainActivity.kt` has no `preferredDisplayModeId`/`setFrameRate` re-assertion. Nothing in Dart ever measures actual cadence.

**Research.** Flutter issue `#192600` (Sep 2026) documents OEM game-optimizers classifying unlisted apps as games and hard-locking them to 60 Hz at the driver level (`setScreenEffect(pkg, 60, 254)`) — manifested as "Flutter is stuck at 60 FPS on 120 Hz phones" (`#160952`, still open). The documented mitigation is `android:appCategory="productivity"` (plus toggling the app off in OEM Game Booster). Android 15/16 per-app adaptive refresh rate wants a frame-rate **vote** (`Surface.setFrameRate` / API 35 categories; the `refresh_rate` 2.0 package supports API 36 ARR evidence + a FlutterSurfaceView vote). Battery Saver caps refresh at 60 Hz by design (AOSP multiple-refresh-rate doc).

**Fix (P0).**
1. Add `android:appCategory="productivity"` to `<application>`.
2. Verify actual cadence on the owner's real 120 Hz phone: `adb shell dumpsys SurfaceFlinger --latency <surface>` or the `refresh_rate` package's overlay/benchmark; compare DevTools frame intervals against 16.7/11.1/8.3 ms.
3. Only if the vote proves necessary on the owner's device: add a startup `preferredDisplayModeId` re-assert in `MainActivity.onCreate/onResume` (coordinate — the timetable agent currently owns `MainActivity.kt`).
4. Wire the **already-built but dead** power-save plumbing: `MainActivity.kt:111–121` exposes `studli/motion powerSaving` + a `power` broadcast, but **no Dart code consumes it** (grep: zero hits). Use it to auto-demote to lite tier in power-save (and restore on exit), which is also energy-substantive.

**Acceptance:** on a 120 Hz device at full battery, DevTools shows sustained ~120 Hz intervals during scroll/tab-swipe; janky-frame % baseline recorded.

### F2 — P1 — Reader chrome toggle relayouts the PDF viewer every frame

**Evidence.** `reader_page.dart:878–884` wraps the body in `AnimatedPadding` (200 ms, `Motion.chrome`) so the pdfrx viewer **changes layout size** while chrome animates; the dock below it is a `StudliFrost` (BackdropFilter σ20) and the PDF itself is faded via `AnimatedOpacity` on reveal (`:842–846`). Explore-confirmed: no RepaintBoundary around the viewer; the chrome layer animates an `Opacity` over the frost for the full 200 ms.

**Research.** Layout-changing properties (padding/size) are the canonical avoid-list; transform/opacity are the compositor-friendly ones (Flutter best practices + `saveLayer` guidance). Blur and platform-view/texture compositing under Impeller are current open-cost issues (`#180831`), and blur was halved in cost in 3.22 but not free.

**Fix (P1).** Keep the *visual* 1:1 chrome motion but stop re-laying out the viewer:
- Preferred: give the viewer a **fixed viewport** and move it with `Transform.translate` of the exact chrome offset (both bars and page still move as one, zero re-layout; page texture just shifts like iOS scroll-edge).
- Alternative if transform feels wrong for zoom interactions: reduce the animated property surface (animate chrome visuals only; snap padding in one frame under RepaintBoundary) and measure both.
- Always: `RepaintBoundary` around the pdfrx view; drop the viewer-wide `AnimatedOpacity` reveal in favor of the existing skeleton fade-out.
- Note `measureDock()` schedules a post-frame callback on every build (`:197–206`) — cache the measurement by (textScale, orientation) key.

**Acceptance:** profile-mode trace of 10 chrome toggles: no frame >8.3 ms on the target device; chrome bars+page visibly move together.

### F3 — P1 — Import pipeline blocks the UI isolate (biggest "pro" credibility leak)

**Evidence.** `import_page.dart:64–65`: `sha256.bind(File(e.file.path).openRead()).first` — pure-Dart SHA-256 of up to 250 MB **on the UI isolate**, per file, sequential loop with `setState` per file (`:79–80`). `library_store.importFile` re-streams a copy and **re-hashes the entire copied file** (per audit of `library_store.dart:680–686`) and probes PDF/image headers (`:635–668`) — again on the UI isolate. Cancel (`stopInspect`, `:61`) is checked only at loop top, so the in-flight hash always completes. Also, `busy` is set **after** the free-space `await` (`:124–136` vs `:157–163`) — the Save button is live during that await, so a fast double-tap can start two save loops (re-entrancy bug).

**Research.** Since Flutter 3.29, Dart and platform/plugin work share one thread on mobile; synchronous work directly eats frame budget. Isolate offload is the standard answer; `sqflite` itself demonstrates correct off-UI-thread plugin work (2.0.3+ threadpool), but pure-Dart `crypto` does not.

**Fix (P1).**
- `await Isolate.run(...)` (or `compute`) for: file hash inspect, post-copy verification hash, and header probing. Keep hashing *inside* the copy pipeline so integrity guarantees are unchanged.
- Check the cancel flag inside the hash chunking (or accept file-granular cancel and say "Finishing this file…" like the save path does at `:509–516` — honest feedback instead of a lying "Stopping").
- Move `busy = true` before the free-space await (or disable the button immediately on tap).
- Optional: show per-file progress from the streamed hash instead of per-file increments.

**Acceptance:** importing 20 PDFs (~200 MB total) in profile mode: main-thread janky frames < 1 %; cancel during file N stops after ≤ the current file with truthful copy; double-tap cannot double-submit.

### F4 — P1 — Indexing/Settings/Storage query churn and blank flashes

**Evidence.** `settings_page.dart:565–573`: `IndexProgressPage` builds `store.materials(limit: 100000)` inside `ListenableBuilder` on **every** `progressNotifier` tick, then rebuilds every `ListTile` (`:587–625`). `StoragePage` re-issues `storageBytes`/`rawQuery`/`freeSpace` futures inside `build` (`:750–765`, `:796–797`). `_SettingsPageState` re-issues totals on `dirty` (`:46–49`, `:68–79`) with `FutureBuilder` dropping back to `waiting`, so totals/labels **blink blank** on any store change.

**Research.** Scoped rebuilds + memoized futures; `AnimatedBuilder`/`ListenableBuilder` with `child`; avoid per-tick re-queries (Flutter best practices). Skeletons/spinners are for honest waits — *blinking blank text* is neither.

**Fix (P1).**
- `IndexProgressPage`: keep a lazily-built `ListView.builder` of the in-progress items from the scoped notifier (the indexer already exposes per-item progress since Session 10 — listen to what the tick reports, don't re-query the DB).
- `StoragePage` + Settings totals: memoize futures keyed by store generation; only rebuild the figure text via a small `ValueListenable`.
- Never unmount a `FutureBuilder` into `waiting` for a refresh — keep last value until new data arrives (or crossfade digits).

**Acceptance:** during a 2 000-file indexing run, Settings never blanks and stays scrollable; `flutter run --profile` shows no frame >16 ms while the Index page is open.

### F5 — P1 — Search results build everything at once

**Evidence.** `search_page.dart:614–647`: all hits live in **one `Column` inside a single ListView slot**; each card fires `resolvePages` (memoized per card after first build — good) plus `HighlightSweep` `TextPainter` layout per row (`:894–905`); "Show more" bumps limit +30 instantly (`:648–657`). Results appearance is one 100 ms `FadeIn` for the whole block; non-empty→non-empty swaps never fade (`FadeIn` doesn't restart).

**Fix (P1).** Convert to `ListView.builder`/`SliverList` with per-card construction; defer `resolvePages` until the card is actually in the viewport (visibility-based). Keep the instant query (<1 ms budget locally — do not add spinners or skeletons to local search; research shows skeletons help perception of *waiting*, and there is no wait here). Optionally key the results block by query hash so the fade reads as "new results".

**Acceptance:** typing in a 5 000-material library maintains 120 Hz on the target device; opening a result with 900 pages does no DB work until scrolled into view.

### F6 — P1 — Subjects futures re-created per keystroke

**Evidence.** `library_shell.dart:1508` / `:1528–1532`: `AllSubjectsPage` `FutureBuilder` recreates `store.subjects()` on every build (every keystroke in the filter field). `subject_forms.dart:201–202`: `SubjectSelector` does the same. Both can flash stale content and spam the DB.

**Fix (P1).** Memoize the future in `State` (invalidate on `subjectsNotifier`), and rebuild only the list region.

### F7 — P2 — Favorites removal has an artificial 360 ms hold + a stuck-row failure mode

**Evidence.** `library_shell.dart:1821–1828`: `removingFavorites.add(id)` → `setState` → **hard-coded 360 ms delay** → real toggle → removal; a thrown toggle leaves the id in the set (row permanently collapsed/`IgnorePointer`d via `_FavoriteExit` `:1657–1679`, `:2093–2094`).

**Fix (P2).** Remove the artificial delay (let `_FavoriteExit` animate the real removal), make the operation optimistic with rollback on failure (`readableError` snackbar), and always clear the id in a `finally`.

### F8 — P2 — Reorder waits for the DB before the shelf settles

**Evidence.** `library_shell.dart:1061–1077`: `reorder()` awaits `store.reorderSubjects(...)` before clearing `dragOrder`/`dragged`; the row stays in lifted state during the DB round-trip.

**Fix (P2).** Optimistic: apply the new order locally, fire the write, revert (with a small `Nudge` + error snackbar) on failure. This is the local-first pattern Linear's feel is built on (data lives in client; actions complete in ms).

### F9 — P2 — Haptic craft: double-fire bug, legacy Android constants, missing moments

**Evidence.**
- **Double-fire:** checking a note line fires `Haptics.checkbox` in `CheckStrike.didUpdateWidget` (`motion.dart:529`) **and** in `LivingInkCheckbox` (`motion.dart:689`). Unchecking fires only `CheckStrike`. So check = two buzzes, uncheck = one: an unambiguous feel bug.
- **Android mapping** (`Haptics` at `motion.dart:141–159`): `lightImpact→VIRTUAL_KEY`, `mediumImpact→KEYBOARD_TAP`, `vibrate→LONG_PRESS`. No `selectionClick`, no success/hold feedback; `error` = two `LONG_PRESS` vibrations 56 ms apart — likely harsh/buzzy on many devices.
- **Missing moments:** bookmark toggle (`reader_page.dart`), PDF page-flip commit, image swipe page-commit, import completed, backup saved, restore completed all pass silently. There is no audio anywhere (fine).
- **Gate misuse:** the only guard besides the user toggle is `accessibleNavigation` (TalkBack) — not the haptics-relevant setting; system touch-feedback is honored by the platform automatically.

**Research.** Flutter's engine maps the 8 `HapticFeedback` methods to fixed `HapticFeedbackConstants` (`PlatformPlugin.java`); on Android 10+/API 30+ the platform offers device-tuned `VibrationEffect.createPredefined(TICK/CLICK)` and `VibrationEffect.Composition` primitives (`TICK/CLICK/THUD/SPIN…`, amplitude-scaled) that Flutter cannot reach. `haptic_feedback` 0.8.0 (verifier: achim.io, ~Sep 2026, Flutter 3.47+) wraps these with iOS alignment and primitives-by-default on API 30+, constants opt-in (it does auto-merge `VIBRATE` into the manifest — acceptable, note it). Known Flutter bug: some Samsung models no-op all `HapticFeedback` impacts (`#144226`) — test on real Samsung/Xiaomi hardware. Android's own design rules: strength ∝ importance × frequency, press > release, negative > positive, keep repeatables subtle.

**Fix (P2).**
1. Single owner for the checkbox haptic (delete the fire in `LivingInkCheckbox`; keep `CheckStrike`, which survives the note-editor path where PressScale's child is a Stack and its own checkbox branch never fires).
2. Add a `HapticKind.selection` (map to `selectionClick`, or primitive `TICK` via package) for precisely the moments MRP-1 wants: type-filter change, hearts, reminder toggles — keep the documented 5-moment restraint, extend narrowly.
3. Add `success` moments: import batch complete, backup saved (native side already verifies — `MainActivity.onActivityResult`), restore complete; and a `warn/error` that is not two shotgun `LONG_PRESS` vibrations on API 30+.
4. Either adopt `haptic_feedback ^0.8.0` (smallest correct path, one dependency) or add one native `VibratorManager` method to the existing `study_library/platform` channel (VibrationEffect.Composition behind `Vibrator.arePrimitivesSupported()`, predefined TICK/CLICK on 10+, legacy constants below, VIBRATE permission needed for the direct Vibrator path). A package with a verified publisher is the pragmatic world-class choice; the native route avoids the dependency and integrates with the existing channel.
5. Test matrix: Pixel-class (rich primitives), Samsung (no-op bug), Xiaomi (OEM tuning), low-end.

**Acceptance:** counting every haptic in a scripted journey: check/uncheck a line = 1 each; import-complete buzzes once; no double buzzes anywhere; Samsung device shows *some* haptic (or documented fallback).

### F10 — P0 — Reduced motion: iOS gap + helper split-brain + ungated leftovers

**Evidence.**
- `Motion.reduced` reads only `MediaQuery.disableAnimationsOf` (`motion.dart:85–88`). `main.dart:200–205` injects the in-app "reduced" setting into that flag — good. But **iOS Reduce Motion** arrives via `dart:ui.AccessibilityFeatures.reduceMotion` which does **not** set `disableAnimations` (Flutter docs); there are **zero** references to `reduceMotion`/`accessibilityFeatures.reduceMotion` in `lib/`. On iOS, every reduced-motion fallback silently fails.
- Three competing helpers: `Motion.reduced/time` (motion.dart), `motionTime(context, store, …)` (design.dart:237–246, additionally treats `accessibleNavigation` as reduced — different semantics!), and raw `store.motion` checks (main.dart:187–195, settings).
- Ungated leftovers (examples): `ToggleMark` reverseDuration raw (`motion.dart:1066`); import page `TweenAnimationBuilder` 160 ms + busy `AnimatedSwitcher` 250 ms not gated (`import_page.dart:484, :498–504`); `DelayedLoader` raw `Motion.fast` (`:842`); `HeaderMonogram` calls `Motion.reduced(context)` in `initState`'s async closure (works by luck of timing).
- `MotionList` (FLIP list, `motion.dart:1289–1378`), `Motion.illustrationEntrance`, `Motion.handoff`, `Motion.inkStep`, `Motion.scrim` are **dead** (grep: definitions only). Dead code is rot risk in the one file everything imports.

**Fix (P0).**
- Central, one-line root fix: in `main.dart`'s builder, read `WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.reduceMotion || the existing flags` when constructing `MediaQueryData.disableAnimations` (plus listen to `onAccessibilityFeaturesChanged` to refresh). Then **delete** `motionTime` and mode-switch call sites onto `Motion.reduced/time` so there is exactly one semantic.
- Gate the listed leftovers with `Motion.time`.
- Delete dead tokens/`MotionList` (or promote `MotionList` if a reorder-FLIP is planned — the shelf reorder already has its own seat-glide, so deletion is honest).

**Acceptance:** on Android + iOS, toggling system Reduce Motion + in-app "reduced": every sheet/dialog/container/pager/reveal becomes a crossfade or instant; no movement remains. Add unit/widget tests asserting both flag paths.

### F11 — P1 — Container route: destination first-build/raster inside the flight window

**Evidence.** `_ContainerTransform` lays the destination out full-size from frame 0 (`OverflowBox`, `motion.dart:1212–1223`) with `Opacity` + `RepaintBoundary`; a heavy destination (reader with pdfrx mount, note editor with subjects query) builds and rasterizes inside the 300 ms.

**Research.** Framework `TransitionRoute.allowSnapshotting` defaults true and `SnapshotWidget` exists (verified locally `widgets/routes.dart:171`, `snapshot_widget.dart`); custom transition builders don't use it — wrapping the destination in `SnapshotWidget` during flight can collapse repeated raster to one snapshot texture. Also relevant: pdfrx mounts one frame after route paint (`reader_page.dart:364–369` — good, keep).

**Fix (P1).** Experiment: wrap destination in `SnapshotWidget` within `_ContainerTransform` (kept only while `animation.isAnimating`), measure on the owner's low-end device; if no gain, keep current design (it is already one layer leaner than the old implementation). Defer heavy destinations' first build by one frame when `MotionScope.lite` (cheap win on weak GPUs).

**Acceptance:** profile `<Image>` first-open and note-open: no frame > budget on the target device; if not achievable, document the offender.

### F12 — P2 — Image viewer: double-tap anchoring, tap latency, decode cost

**Evidence.** `motion_image_viewer.dart:211–212`: `onTap` + `onDoubleTap` on the same detector → **single-tap chrome toggle waits the ~300 ms double-tap timeout** (perceived dead tap). Double-tap zoom is **center-anchored** (`:212–224`) while the reader's is focal-anchored (`reader_page.dart:726–735`) — inconsistent muscle memory. Whole stack (current + 2 neighbors) rebuilds per frame via one merged `AnimatedBuilder` (`:325–363`) with no per-page `RepaintBoundary`; each image decodes at `maxEdge: 2400` (`:179`) — up to three ~5 760×2 400 decodes for large photos.

**Fix (P2).**
- Fire the single-tap toggle **immediately** on tap-up and make double-tap zoom *also* toggle twice (net-zero) — the classic zero-latency compromise: instant chrome feedback + double-tap zoom preserved.
- Focal-anchor the double-tap like the reader.
- Per-page `RepaintBoundary`; decode via viewport-aware `cacheWidth` (e.g. `2×` logical width) instead of blanket 2400; keep the spring dismiss (its constants `450/26` + velocity handoff are right).
- Add a subtle page-commit haptic (P2 with F9).

### F13 — P2 — Reader page-flip does not track the finger (known tradeoff; decide consciously)

**Evidence.** `reader_page.dart:216–269`: drag is **end-arbitration only** (edge/intent/angle/flick/projection constants at `motion.dart:63–65`), then a spring commit with velocity handoff; the page never follows the finger 1:1. This was deliberate (pdfrx owns gestures).

**Research.** Direct manipulation (content glued to finger) and interruptibility are the first two fluid-interface principles; Things/Books-class readers drag pages 1:1. However, pdfrx's gesture surface makes true 1:1 hard without a custom overlay.

**Fix (P2, stretch).** Option A (recommended now): keep end-arbitration but strengthen the *response*: begin the commit animation visually earlier (fire spring on *flick* detection rather than release), and add the rubber-band page-follow preview only in `MotionScope` full tier via an overlay that translates the viewer during `pdfUpdate` (no pdfrx changes). Option B (later): native page view with pdfrx rendering into it. Explicitly document Option A as the chosen feel.

### F14 — P2 — Reader find/tools panels jump the viewport with zero animation

**Evidence.** `reader_page.dart:929–936` (find, 220 px) and `:941–948` (tools, 250 px) appear/disappear abruptly, jumping the PDF.

**Fix (P2).** Animate the panel height (`AnimatedSize`/`AnimatedContainer`, `Motion.chrome`, `fastEaseInToSlowEaseOut` consistent with chrome) with focus transfer after the frame; keep chrome timing unified.

### F15 — P3 — Tea cup idle budget + dead power wiring

**Evidence.** `tea_cup.dart`: day-long `repeat()` ticker (correctly paused on TickerMode/offscreen/reduced, `:52–109`), steam = 3 wisps × 26 points with **per-frame Path allocation** (`:229–267`), cup variant swap every 125 ms, visibility test schedules a post-frame callback per scroll tick (`:88–109`). Also the `studli/motion` power-save channel is unused (F1).

**Fix (P3).** Cache steam geometry per phase step (quantize), cap repaint rate under `MotionScope.lite` (e.g. 30 fps) or power-save, and auto-demote when `powerSaving` reports true (F1 wiring). Keep the artwork and reactions untouched (Screen 15 deferral).

### F16 — P3 — Opening timeline compression + per-frame painter alloc

**Evidence.** `opening.dart:112–115` controller duration `Motion.opening` = 1050 ms; `:207` normalizes to `ms = value * 1950` — i.e. the entire designed 1 950 ms choreography plays at **0.54×** (~1050 ms wall clock). AnimatedBuilder rebuilds the whole column per frame and allocates a `_LogoPainter` per frame (`:225`); path/metric caches exist (`:291–292`).

**Fix (P3).** Decide the intended wall-clock target (recommend ~800–1000 ms total; it currently *is* ~1050 ms but the constants imply otherwise), then fix the normalization constant and comment so future edits are honest. Allocate one painter (or paint via two CustomPaints) instead of rebuilding the column each frame. Not a user-visible bug today; a maintainability + micro-perf fix.

### F17 — P2 — Backup "progress" is simulated theater

**Evidence.** `backup_pages.dart:49–57`: `Timer.periodic` 180 ms increments a counter while the real export is a single `await`; the label "Packaging item X of Y" (`:226–230`) is decorative. Timer not lifecycle-aware (route pop disposes; backgrounding mid-export keeps ticking).

**Fix (P2).** Either emit real progress from `backup_service` (preferred; the export walks materials — easy per-item callback) or go indeterminate with honest copy ("Packing your library…"). Also add success haptic + `SuccessCheck` is already there (`:261+`) — pair with F9.

### F18 — P3 — Subject book ripple is occluded; dead affordances

**Evidence.** `subject_book.dart:81–84`: `InkWell` sits **under** the opaque `StoryArt` (`:87–144`), so the ripple is never visible; press feedback is the lift scale only. `scheduleSlotTick` (`library_shell.dart:930–979`, listener `:1024`) writes `lastSlot` that nothing reads. `bookActions` (`:1454–1492`) is unreferenced. `subject_forms.dart:92–102` builds a `SharedElement`/Hero tag from the live `name.text` with **no matching source Hero** — no flight can ever occur.

**Fix (P3).** Remove the invisible InkWell (keep `PressScale` lift) or layer the splash above art; delete dead slot-scan logic; delete `bookActions`; resolve the dead hero (either implement a real list→editor hero from the subject card, or remove the tag). Keep the shelf's existing cup/seat/reorder choreography untouched.

### F19 — P2 — Note editor: checklist row cost, mode-switch abruptness, focus details

**Evidence.** `note_editor.dart:186–306`: every checklist line builds `CheckboxListTile` + `Stack` + `PressScale` + 2 custom painters + strike painter; the real checkbox is transparent with zero splash (`:223–236`) and the visible one is `IgnorePointer`'d (`:253–267`) — touch target is 36×36 (`motion.dart:721–723`) vs 48 dp guideline. Entering/leaving checklist mode swaps `TextField↔Column` with **no transition** (`:908–916`); toggling rewrites the glyph in place (`:207–215`). Word count + subjects already scoped (good).

**Fix (P2).** Grow the checkbox target to 44–48 dp; crossfade the mode swap (`FadeThrough` already exists); for long notes convert the checklist to a lazy list; consider dropping the transparent real checkbox for a directly hit-tested custom one (fewer nodes, clearer semantics). Keep ink fill / strike draw / bounce as-is — they are the Things-3 moment done right.

### F20 — P3 — Sheets, dialogs, theme surfaces: micro-consistency pass

**Evidence.** Sheets already get M3 drag handles via theme + route defaults (verified: `bottom_sheet.dart:362–363` honors `BottomSheetThemeData.showDragHandle` = true in `design.dart:181`; `ModalBottomSheetRoute` default `enableDrag`). Dialog scale `.90` with easeOut is within Emil's rules (dialogs stay centered). `showMenu` uses `AnimationStyle` 250/150 (`library_shell.dart:1164–1168`). Remaining nits: `subject_forms.dart` can stack a second sheet over the parent bulk sheet (`:213–281`) and pushes the editor directly (`:307–315`) — decide one modal grammar; timetable sheets/switch rows lack the app-wide `PressScale` wrap and any haptics (advisory, §7).

**Fix (P3).** A 30-minute consistency sweep; no structural change.

### F21 — P2 — Motion physics: token-quality upgrade toward Apple's two-knob springs

**Evidence.** Springs `smooth (640/46)`, `snappy (380, ζ.78)`, `pager (380/28)`, `press (700/56)`, `imageDismiss (450/26)` (`motion.dart:45–61`). These are hand-tuned and mostly good (`press` is non-overshooting per MRP-1; `pager` ζ ≈ .72 gives a subtle paper settle). But the vocabulary is missing a **semantic mapping**: Apple's model is (response, dampingFraction) per interaction class; WWDC23's `SpringDescription.withDurationAndBounce` (verified in SDK) gives SwiftUI-parity with one line and readable params (`bounce ≤ .15` subtle, `.3` noticeable, never > .4 for utility).

**Fix (P2, tuning only).** Define 3–4 *semantic* springs via `withDurationAndBounce`/damping-ratio and map them by role: **utility/nav** (response .30–.35, bounce 0), **surface/container** (response .40, bounce ~0), **sheet/drawer** (response .40–.50, bounce ≈ .08–.15), **playful/gesture-momentum** (bounce only when the gesture had momentum — WWDC18 rule). Keep current numeric behavior where it already feels right; this is about making tuning legible and consistent. Do not add bounce to scroll/utility paths (Emil/HIG both warn).

### F22 — P3 — Search/copy details

`clearRecent` forces a 180 ms delay before clearing (`search_page.dart:149–162`) — arbitrary; make it immediate with a real transition. Result rows have no dedicated Material ancestor (ink plane = Scaffold, `:922–924`) — verify ripple clipping. Timetable strip "Now / Up next" is computed once per load and never re-ticks (`timetable_pages.dart:375–424`) — advisory to the other agent, §7.

---

## 4. Scorecard

| Dimension | Now | World-class target | Blocking findings |
|---|---|---|---|
| Launch → first frame | Paper frame-0 + splash gating are excellent | Same | F16 (cosmetic) |
| Frame pacing at panel Hz | Unverified; 60 Hz lock risk | Verified sustained 120 Hz on target device | **F1** |
| Reading (PDF) smoothness | Suspect chrome toggles, no 1:1 flip | Chrome transform-only; <8.3 ms toggle frames | **F2**, F13, F14 |
| Heavy work (import/backup) | UI-thread hash; fake progress | Isolate hashing; real progress; 1 haptic | **F3**, F17 |
| Data surfaces (search/settings/subjects) | Eager builds, query churn, blank flashes | Lazy, scoped, memoized | F4–F6 |
| Haptics | Double-fire; legacy constants; gaps | 5–7 semantic moments, primitives on API 30+ | **F9** |
| Reduced motion | Android partial; iOS none; split helpers | One semantic, both platforms, tested | **F10** |
| Gesture physics | Strong (pager/nav/press/dismiss) | + earlier flick response; semantic springs | F21, F13 |
| Visual craft (frost, squircle, typography) | High | Keep; sweep nits | F20 |
| Feedback honesty | Mostly good; 3 theater spots | Zero theater | F3, F7, F17 |

---

## 5. Research Digest (what "world-class" is defined as, with sources)

### 5.1 Motion craft
- **Emil Kowalski** (animations.dev; emilkowalski.ski — Linear web team). Easing blueprint: entrances/exit → ease-out; on-screen move/morph → ease-in-out; never ease-in for UI; built-in curves "too weak"; his token `cubic-bezier(0.23,1,0.32,1)` **is** `Curves.easeOutQuint` and is exactly what `Motion.easeOut` already uses. Duration tiers: press 100–160 ms; tooltips 125–200; dropdowns 150–250; modals/drawers 200–500; general UI <300; exits ~20 % faster; stagger 30–80 ms; **zero animation for 100+/day actions**; never enter from `scale(0)` (0.90–0.95 + fade); press = `scale(.97)`; popovers scale from the trigger, dialogs centered; use transitions (retarget from current value) not keyframes for re-triggered UI; exit where you entered. Drawer: Ionic curve `cubic-bezier(.32,.72,0,1)` @500 ms "closely matches iOS". Sources: emilkowalski.ski/ui/7-practical-animation-tips, /building-a-drawer-component, /great-animations, /agents-with-taste; github.com/emilkowalski/skills (2025). (Vaul repo now unmaintained; principles still cited.)
- **Apple WWDC18 "Designing Fluid Interfaces" (session 803).** Response must begin on touch-down; hunt every 10–100 ms of latency; direct manipulation 1:1 with grab offset; constant interruptibility and redirection; **springs described as (damping, response), not durations**; "springs don't need to be springy" (start at 100 % damping); reward momentum with overshoot only when the gesture had momentum; momentum projection `v/1000 · d/(1−d)`, `d = .998` normal / `.99` fast, snap to the nearest endpoint to the *projection*; velocity handoff (sheet sample: damping .8, response .3i); rubber-band constant `.55`. developer.apple.com/videos/play/wwdc2018/803 (2018-06-06), with code samples (nathangitter, 2018).
- **WWDC23 "Animate with springs" (2023-06-09).** New model: duration + bounce; bounce ≤.15 subtle, .3 noticeable, be cautious >.4; default 0 when unsure. Conversion (community-corrected, kvin.me 2024): `stiffness = (2π/T)²`, `damping = (1−bounce)·4π/T`. Flutter 3.47 ships `SpringDescription.withDurationAndBounce` (verified in local SDK `spring_simulation.dart:58–139`) = SwiftUI parity.
- **Apple HIG Motion (2025-09-09).** Motion optional; never block input behind animation; avoid motion on frequently repeated interactions; make motion purposeful.
- **iOS 26 Liquid Glass (WWDC25 session 219, 2025-06).** Material and motion designed together: controls scale/bounce/shimmer on touch; glass materializes/morphs; Reduce Motion "decreases intensity… disables elastic properties". No published durations — match feel, not numbers. Cultured Code shipped exactly this in Things 3.22 (blog, 2025-09-15): "glassy buttons that respond to your touch with a subtle glow and scale", Magic Plus "slightly deforms its shape in response to your movements".
- **Things 3** (culturedcode.com features; MacStories 2017; Pratt critique 2020): springs on every pop; Magic Plus drag-to-postpone/create; haptic on check; **confirmation before unusual uncheck** (anti-slip).
- **Linear** (Karri Saarinen, substack interview 2023; localfirst.fm #15 with Tuomas Artman, 2024-10): high-frequency product → local-first data, actions in ms, sync in background; keyboard only feels great if the product is fast. Optimistic UI is core feel, not a nicety.
- **Rauno Freiberg** (rauno.me/craft, 2023-07): "invisible details" — reuse real-world metaphors; interruptibility/momentum must survive; **novelty budget: the more frequent the action, the less motion it may carry**.
- **Perceived performance**: Nielsen 0.1 s/1 s/10 s (1993, reaffirmed); acknowledge input in 50–100 ms (MDN, 2025-02-25); skeleton screens improve *perceived* speed (ECCE'18 study) but spinner users found content faster on first visit — skeletons are for waits, not instant local results.

### 5.2 Flutter smoothness @120 Hz
- Frame budgets: 16.7 ms @60 / 11.1 @90 / **8.3 ms @120** (docs.flutter.dev/perf/metrics, updated 2026-05).
- **Impeller** default on Android API 29+ (Vulkan, GLES fallback); opt-out deprecated in 3.38; 2026 roadmap removes Skia on Android 10+ (flutter.dev/blog/flutter-darts-2026-roadmap; docs.flutter.dev/perf/impeller). Open Impeller-vs-Skia regressions: `#169423`, `#180831` (platform-view/texture cost on low-end; texture path fixed Aug 2026, platform views remain).
- **120 Hz lock**: `#160952` open; `#192600` (2026-09): missing `android:appCategory` → OEM game optimizer 60 Hz driver lock; fix `appCategory="productivity"` + Game Booster toggles. Android ARR/frame-rate guides (source.android.com/docs/core/graphics/multiple-refresh-rate; developer.android.com/media/optimize/performance/frame-rate); `refresh_rate` 2.0 package (API 36 ARR evidence, cadence overlay). iOS: `CADisableMinimumFrameDurationOnPhone` (future work — no `ios/` yet).
- **Cost model**: partial `Opacity`, `ColorFiltered`, `ShaderMask`, `BackdropFilter`, antialiased `ClipPath` force offscreen buffers (docs.flutter.dev/perf/best-practices); debug with `debugCheckerboardOffscreenLayers`. Full-screen `BackdropFilter` during scroll remains a top suspect in `#180831`'s repro even after the 3.22 blur halving (flutter.dev/blog/whats-new-in-flutter-3-22).
- **Since Flutter 3.29** Dart + platform/plugin work share one thread on mobile — synchronous hashing on the UI isolate *is* frame budget (docs.flutter.dev/resources/architectural-overview). sqflite 2.0.3+ moved channel calls to a thread pool (changelog) — the model to expect.
- **APIs/patterns**: `RepaintBoundary` semantics + warning not to over-shatter layers (`#101810`); `AnimatedBuilder child` scoping; `MediaQuery.sizeOf/viewInsetsOf`; `TickerMode` to stop hidden animations; `FadeTransition` over per-frame `Opacity`; `itemExtent`/`prototypeItem`, `cacheExtent`, lazy builders; `Image(cacheWidth:)` (4K-at-thumbnail ≈100× memory reduction, image.dart 3.44); `precacheImage` ahead of the viewport; flutter_svg `raster` strategy / precompiled `.vec` via `dart run vector_graphics_compiler` for scroll-heavy assets (pub.dev/packages/flutter_svg).
- **Transitions**: `PredictiveBackPageTransitionsBuilder` is the default Android transition; `PopScope` + `android:enableOnBackInvokedCallback="true"` (docs.flutter.dev/platform-integration/android/predictive-back, 2026-08-18). `Easing` class exists (`material/motion.dart:161`); M3's *spring* motion system is **not** in Flutter — use `SpringSimulation`/`withDurationAndBounce` (m3.material.io motion overview, 2025-05).
- **Measurement**: profile mode only; DevTools Performance + Enhance tracing (widget builds/layouts/paints); `SchedulerBinding.addTimingsCallback` → FrameTiming (build/raster/totalSpan), report percentiles not averages (docs.flutter.dev/perf/metrics); integration_test `traceAction`; on-device Hz via `dumpsys SurfaceFlinger --latency`.

### 5.3 Haptics & platform conventions
- Flutter → Android constant mapping (engine `PlatformPlugin.java`): `selectionClick→CLOCK_TICK`, `lightImpact→VIRTUAL_KEY`, `mediumImpact→KEYBOARD_TAP`, `heavyImpact→CONTEXT_CLICK` (API 23+), `vibrate→LONG_PRESS`; `success/warning/errorNotification` → `CONFIRM/…/REJECT` (API 30+, silent below). None need `VIBRATE`; all honor the system touch-feedback setting; known Samsung no-op bug `#144226`.
- Chiefs: `VibrationEffect.createPredefined(EFFECT_TICK/CLICK)` (Android 10+); `VibrationEffect.Composition` primitives `TICK/CLICK/THUD/SPIN/…` with amplitude (API 30/31+, gate `arePrimitivesSupported()`); preferred-builder API evolving into Android 16+. `haptic_feedback` 0.8.0 wraps all of this with iOS alignment (primitives default API 30+, constants opt-in; auto-merges VIBRATE; `prepare()` iOS-only). Android haptics design rules: developer.android.com/develop/ui/views/haptics/haptics-principles; Pixel haptic design blog (2023-11-15); GBoard removed its strength slider for the system toggle (9to5Google 2024-04-01).
- iOS HIG Playing Haptics: optional, predictable; `prepare()` shortly before, Core Haptics for custom.
- **Predictive back** (Android 14+): default system animation for opted-in apps; Flutter docs above. **Edge-to-edge** enforced from targetSdk 35; opt-out removed in Android 16 — audit SafeArea/`systemGestureInsets` (developer.android.com/about/versions/15/behavior-changes-15). Notifications `POST_NOTIFICATIONS` (13+); exact alarms: `SCHEDULE_EXACT_ALARM` denied by default for new installs targeting 13+ on Android 14, check `canScheduleExactAlarms()`, Play restricts `USE_EXACT_ALARM` (developer.android.com/about/versions/14/changes/schedule-exact-alarms). Full-screen intents restricted since 14.
- **M3 sheets**: drag handle (48 dp target), 50 % initial cap, 28 dp top radius, 640 dp max width (m3.material.io/components/bottom-sheets). Flutter built-ins lack true detents; `smooth_sheets` 1.3.0 (⚠ depends on `material_ui ^1.0.0` since 3.47's Material/Cupertino decoupling) or `wolt_modal_sheet` if needed. Studli's custom sheet already conforms (verified).
- **Typography/a11y**: WCAG text-spacing floors (line-height ≥1.5, letter ≥0.12 em) for books/notes; APCA emerging (WCAG 3 draft 2026-09-10); nonlinear `TextScaler`; never fix text heights; test 1.0–2.0×.

### 5.4 The pattern behind the best-feeling apps
Response budget (visual change on touch-down; no dead taps) → continuity (springs from current value, velocity handoff) → restraint (novelty budget; animate state meaning, not decoration) → harmony (one spring vocabulary + haptics paired to moments; optional per user) → platform honesty (system haptics constants, predictive back, edge-to-edge, platform scroll physics). Linear's local-first architecture is as much "feel" as its curves; Things' anti-slip uncheck confirmation is as much "feel" as its springs. For Studli: the offline-first data layer already supports the Linear model — the remaining gaps are honesty (F17), latency (F12), and platform (F1).

---

## 6. Upgrade Plan

**Guardrails for the implementing agent**
1. **Do not touch** the three deferred artworks (Screen 4 illustration, Screen 15 tea cup visuals/reactions, Screen 21 wax seal) — AGENTS.md mandate.
2. **Coordinate** on files the timetable agent is editing today: `lib/ui/library_shell.dart`, `lib/ui/settings_page.dart`, `lib/ui/design.dart`, `lib/ui/app_icon.dart`, `lib/core/library_store.dart`, `lib/core/backup_service.dart`, `lib/core/platform_bridge.dart`, `android/.../MainActivity.kt`, `AndroidManifest.xml`. Prefer landing platform/manifest + motion.dart-only changes first (low collision), then rebase the rest.
3. No new dependencies except (a) `haptic_feedback ^0.8.0` (justified in F9) or a ≤40-line native addition to the existing channel; (b) dev-only `vector_graphics_compiler` if `.vec` assets are adopted. Everything else is code, not packages.
4. Every phase ends with: `flutter analyze` 0 issues, `flutter test` all green (69 + new), previews regenerated, and a device pass per §6.4. Update `PROJECT_STATE.md` as usual (not done in this session by instruction).

### Phase 0 — Platform truth & one-semantics accessibility (½ day)
| # | Task | Files | Acceptance |
|---|------|-------|------------|
| 0.1 | `android:appCategory="productivity"` | AndroidManifest | App installed; on the owner's 120 Hz phone, `dumpsys SurfaceFlinger --latency` / DevTools intervals show 120 Hz sustained; if not, check Game Booster and escalate to 0.2 |
| 0.2 | (conditional) re-assert preferred display mode in `onCreate/onResume` | MainActivity.kt | 120 Hz sustained after cold start and resume |
| 0.3 | Consume the dead `studli/motion` power channel → auto lite tier in battery saver | MainActivity.kt (none), new small Dart service + `main.dart` wiring | Toggling battery saver demotes blur/shadows/loops live; restoring exits lite |
| 0.4 | Reduced-motion single source: inject `accessibilityFeatures.reduceMotion` at root; delete `motionTime`; gate leftovers (F10 list) | main.dart, design.dart, motion.dart, import_page.dart | Widget tests: each flag path (system Android, system iOS-sim, in-app) zeroes the same animations |
| 0.5 | Baseline capture: profile-mode jank % for 8 scripted journeys (§6.4) on target device | — | Numbers recorded in PROJECT_STATE as the pre-optimization baseline |

### Phase 1 — Kill the frame killers (1–2 days)
| # | Task | Files | Acceptance |
|---|------|-------|------------|
| 1.1 | Reader chrome transform-only motion; RepaintBoundary around viewer; cache dock measurement | reader_page.dart | 10 toggles @120 Hz: no frame >8.3 ms; bars+page move together |
| 1.2 | Import: isolate hashing + probe; busy-before-await; truthful cancel; per-file progress from stream | import_page.dart, library_store.dart | 20-file import: jank <1 %; no double-submit; honest cancel copy |
| 1.3 | IndexProgressPage: scoped rebuilds + lazy list; Storage/settings future memoization; no blanking refresh | settings_page.dart | Indexing 2 000 files: page scrolls at rate; totals never blank |
| 1.4 | Search results → lazy slivers; resolvePages on visibility; "Show more" incremental | search_page.dart | 5 000-item query: no build spike; entry stays <100 ms |
| 1.5 | Subjects futures memoized (`AllSubjectsPage`, `SubjectSelector`) | library_shell.dart, subject_forms.dart | No DB re-query per keystroke (profiler shows single future) |
| 1.6 | Container route: SnapshotWidget experiment on lite/low-end; else document | motion.dart | Reader/note first-open: frame-time budget met or offender documented |
| 1.7 | Delete dead code: `MotionList`, dead tokens, `scheduleSlotTick`/`lastSlot`, `bookActions`, dead hero in subject_forms | motion.dart, library_shell.dart, subject_forms.dart | analyze 0; tests green |

### Phase 2 — Feel craft (2–3 days)
| # | Task | Files | Acceptance |
|---|------|-------|------------|
| 2.1 | Haptics: single-owner checkbox; `selection` + `success` moments; engine upgrade (package or native composition); Samsung/Xiaomi/Pixel matrix | motion.dart + call sites | Scripted journey: 1 haptic per check/uncheck; success confirms on import/backup/restore; no double-fires |
| 2.2 | Image viewer: immediate toggle + double-tap net-zero; focal anchoring; per-page boundary; cacheWidth; page-commit haptic | motion_image_viewer.dart | Toggle feels instant; double-tap zooms at the finger; smooth 3-image swipe |
| 2.3 | Favorites removal: remove 360 ms theater; optimistic + rollback + guaranteed cleanup | library_shell.dart | Unfavorite from list is immediate; failure restores row with error snackbar |
| 2.4 | Reorder: optimistic settle, background write, `Nudge`+snackbar on failure | library_shell.dart | Drop settles the same frame; DB failure visibly reverts |
| 2.5 | Semantic springs pass (utility/surface/sheet/momentum) with `withDurationAndBounce`; flick response earlier in reader | motion.dart, reader_page.dart | Side-by-side feel review on device; no bounce on scroll/utility |
| 2.6 | Reader find/tools panels animate in/out; keep chrome timing unified | reader_page.dart | No viewport jump; matches chrome 200 ms |
| 2.7 | Note editor: 44+ dp checkbox target, mode crossfade, lazy checklist for long notes | note_editor.dart, motion.dart | Touch target measured; toggle pop unchanged (golden test) |
| 2.8 | Backup real progress (or honest indeterminate) + success haptic | backup_pages.dart, backup_service.dart | Progress matches actual material count; backgrounding safe |

### Phase 3 — Polish & proof (1–2 days)
| # | Task | Files | Acceptance |
|---|------|-------|------------|
| 3.1 | Teaching pass: cold-start jank %, per-journey timings re-measured vs Phase 0 baseline; tune tea cup budget; opening timeline constants; search `clearRecent` immediacy | various | Baseline table shows improvement; no regressions |
| 3.2 | Micro-consistency sweep: subject-book ink or remove; sheet grammar; ripple planes; text-scale 2.0 pass on key screens | various | Screenshot matrix at 1.0×/2.0× light/dark clean |
| 3.3 | Reduce-motion + TalkBack/VoiceOver scripted pass on every screen | — | All mandatory actions reachable; no looping/auto-dismiss under `accessibleNavigation` |
| 3.4 | Add regression tests: reduced-motion flags, single haptic per toggle, optimistic rollback, isolated import, chrome no-jump | test/ | Red-then-green; suite grows, all green |
| 3.5 | Update PROJECT_STATE with evidence; archive previews | PROJECT_STATE.md | Report + numbers recorded |

### 6.4 Verification protocol (mandatory per phase)
- **Builds:** debug for functional passes; **profile mode on the owner's real device** for any smoothness claim (`flutter run --profile`); release AOT for final acceptance.
- **Hz:** `adb shell dumpsys SurfaceFlinger --latency <layer>` and/or `refresh_rate` overlay; confirm ~8.3 ms vsync on a 120 Hz panel, and that battery-saver 60 Hz is the only 60 Hz case.
- **Frame metrics:** `SchedulerBinding.addTimingsCallback` behind a debug-only counter (janky % + 90th/99th build/raster); DevTools Performance with "Track widget builds/layouts/paints" for attribution.
- **Scripted journeys (feel checklist each):** cold start → shelf → open book → tab swipe → nav scrub → open PDF → chrome toggle ×10 → page flip → note open → check/uncheck ×10 → search type → open result → back → import 20 files → cancel path → reorder → unfavorite → image viewer swipe/dismiss → backup/restore → theme switch → rotate → keyboard. For each: does feedback begin on touch-down? Is it interruptible? Anything >100 ms with no visual change is a bug.
- **Visual QA:** binary `adb screencap`/pull per AGENTS.md (never pipe stdout in PowerShell); screenshot matrix for changed surfaces before/after; text scale 1.0/1.5/2.0; light/dark.
- **Tests:** targeted motion/interaction tests first, then full suite; new tests must fail on the old behavior (red-check) before passing.
- **Never** claim "buttery" without the profile numbers; keep the honest-number habit this repo already has in PROJECT_STATE.

---

## 7. Timetable Feature — Advisory Only (other agent's in-flight work; do not action from this doc)

Observed during the audit (provisional — feature is unfinished): all pushes use stock `MaterialPageRoute` (no `ContainerRoute` morph from the tappable strip, unlike other rows); wizard step bodies swap via bare `switch` with no `AnimatedSwitcher`; `SwitchListTile`/`ChoiceChip`s are not wrapped in `PressScale` while identical controls elsewhere are; reminders sheet toggles have no haptics; delete/"Cancel just today" have no undo (the `feedback(action:)` pattern exists app-wide); `setOverride`/`deleteClass` lack try/catch + `readableError`; save buttons have no busy guard (double-tap risk); "Now / Up next" strip never re-ticks as wall-clock advances (no timer); no Motion tokens referenced in the feature folder. These are consistency items for the timetable session to adopt when it reaches its polish phase — none require changes to the core motion system.

---

## 8. Full Finding-to-Plan Traceability

| Finding | Phase task | Severity |
|---|---|---|
| F1 platform/Hz | 0.1–0.3 | P0 |
| F10 reduced motion | 0.4 | P0 |
| F2 reader chrome | 1.1 | P1 |
| F3 import isolate | 1.2 | P1 |
| F4 index/storage/settings churn | 1.3 | P1 |
| F5 search eager build | 1.4 | P1 |
| F6 subjects futures | 1.5 | P1 |
| F11 container route raster | 1.6 | P1 |
| F18 dead code | 1.7 | P3 |
| F9 haptics | 2.1 | P2 |
| F12 image viewer | 2.2 | P2 |
| F7 favorites theater | 2.3 | P2 |
| F8 reorder await | 2.4 | P2 |
| F21 spring semantics | 2.5 | P2 |
| F14 reader panels | 2.6 | P2 |
| F19 note editor | 2.7 | P2 |
| F17 backup progress | 2.8 | P2 |
| F13 reader flip | 2.5 (stretch) | P2 |
| F15 tea cup budget | 0.3 + 3.1 | P3 |
| F16 opening timeline | 3.1 | P3 |
| F20 micro-consistency | 3.2 | P3 |
| F22 search copy/details | 3.1 | P3 |

---

## 9. Appendix — Evidence Index (verified in-session)

Key `file:line` anchors used above (all from the working tree as of 2026-10-16):

- Motion tokens/springs/curves: `motion.dart:12–33`, `:42–61`, `:63–65`, `:85–90`, `:91–103`.
- `MotionScope`/`Haptics`: `motion.dart:109–125`, `:129–162`.
- `PressScale`: `motion.dart:245–367` (pointer-down `:304–325`); `FadeThrough` `:369–393`; `StaggerIn` `:395–463`.
- Checkbox/strike: `CheckStrike` `:510–565` (haptic `:529`), `LivingInkCheckbox` `:631–748` (haptic `:689`, target size `:721–723`), bounce `:652–674`.
- `ReaderChrome` `:1080–1114`; `SharedElement` `:1116–1125`; `ContainerRoute` `:1130–1234` (OverflowBox `:1212–1223`).
- `MotionList` (dead) `:1289–1378`; `ListItemExit` `:1380–1458`; `Nudge` `:1499–1558`; `MotionPager` `:1560–1843` (jump exchange `:1778–1799`); `FadeIn` `:1845–1880`.
- Frost/nav: `nav_bar.dart:20–26`, `:56–115`, `:124–182`, `:208–232`, `:280–446`, `:448–518`, `:520–609`, `:611–724`, `:776–803`.
- Theme/sheet/dialog: `design.dart:25–205` (transitions `:67–72`, sheet theme `:179–185`), `StudliPageTransitions` `:207–235`, `motionTime` `:237–246`, `sheet()` `:789–832`, `studliDialog` `:834–870`, `feedback` `:887–900`.
- App root: `main.dart:44–57`, `:88–109`, `:184–232` (reduced injection `:200–205`).
- Import: `import_page.dart:42–44`, `:56–88`, `:106–163`, `:164–169`.
- Shell: `library_shell.dart:190`, `:1023–1024`, `:1061–1077`, `:1657–1679`, `:1821–1828`, `:1993–2009`, `:2086–2094`.
- Opening: `opening.dart:112–115`, `:199–266`, `:287–373`.
- Platform: `AndroidManifest.xml` (no `appCategory`; `enableOnBackInvokedCallback`), `MainActivity.kt:30–80`, `:111–121`, `:154–196`.
- SDK confirmations: `physics/spring_simulation.dart:58–139`, `material/motion.dart:161`, `widgets/routes.dart:171`, `material/bottom_sheet.dart:362–363`.

Known-unverified (to close during Phase 0/1): actual Hz on owner hardware; jank percentages; whether `SnapshotWidget` helps on the target device; OEM frame-governor behavior on owner's phone; iOS behavior (no iOS project yet).

**Deferred artworks untouched and out of scope by mandate:** Screen 4 empty-state art (`assets/studli/screen-04-1.svg`), Screen 15 tea cup visual/reactions (`assets/studli/icon-tea.svg` + `tea_cup.dart` artwork), Screen 21 wax seal (`assets/studli/screen-21-stamp.svg`).

---

*This document is the full audit + upgrade plan requested. Implementation is intentionally NOT started — one MD file was added, nothing else was modified. Hand Phase 0 to the implementing session first; it is the smallest change set with the largest measured effect on "buttery 120 Hz".*
