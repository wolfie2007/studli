# Main navbar review — 22 October 2026

Scope: findings before implementation. Read the complete `lib/ui/nav_bar.dart`, its shell integration, complete `MotionPager` and content-drag recognizer, motion tokens, shared frost callers in reader/editor, theme/icon rendering and all eight destination SVGs. Traced selection ownership, nested Library navigation, restoration, deep-link tab changes, search focus, list padding and relevant navigation/motion/accessibility/visual tests. No application source changed.

Baseline capture was skipped at the owner's request. These are code and host-widget findings, not fresh emulator pixel or motion approval. Emulator-5554 was connected; no deployment, fixture reset, screenshots or recordings were performed. No claim about physical-device frame rate or perceived smoothness is made.

## Priority findings

### N01 — P1: Library selection actions leak onto other tabs [reproduced]

`lib/ui/library_shell.dart:747` passes selection whenever Library has selected items, without checking `tab == 0`. The Library stack and selection remain mounted on tab changes. A deep link to Settings/Search/Favorites uses `goToTab`, which does not clear or scope that toolbar.

The real-shell diagnostic selected a note, invoked the production `goToTab(3)` entry point and observed `StudliNav.selected == 3` with the old selection still attached and Move hit-testable. The ordinary tab controls are replaced, and actions on Settings still target the hidden subject. The diagnostic used the same production tab method as deep links; it did not send a native deep link.

Fix: render selection actions only for their owning visible route/tab. Explicitly decide whether leaving preserves or clears selection; either policy must prevent cross-page actions. Test all destination links while selecting and return to Library.

### N02 — P2: Selection toolbar clips even at ordinary phone width [reproduced]

`lib/ui/nav_bar.dart:761` places count + three unconstrained `TextButton.icon` widgets into a single fixed-height row. `spaceEvenly` does not make their intrinsic widths fit.

Measured Flutter layout errors: real shell at 390 logical pixels, default text, one selected item: **63 px overflow**. Isolated bar at 390/default text/count 12: **78 px**. At 320/200% text/count 12: **307 px**. The frosted capsule clips its children, so overflow can hide actions in production.

Fix: give actions bounded slots and an intentional narrow/large-text layout. Permit toolbar height to adapt where necessary and update content clearance. Test multiple count lengths, 320/390/411 widths and 100/130/200% text.

### N03 — P2: Drag begins half a destination away from the finger [reproduced]

`lib/ui/nav_bar.dart:506` converts x to `(x - inset) / cellWidth`; painting at line 858 converts index to `inset + (index + .5) * cellWidth`. The inverse is missing the half-cell correction. It also fails to retain the initial grab offset.

A **7 px** movement from the Library icon center produced progress **0.581871**, although the finger moved only 0.081871 cells. A tiny intentional scrub can therefore cross the next destination's rounding threshold. Starting on an inactive destination can also produce an immediate discontinuity from the current selection.

Fix: define grab behavior first, then use one coordinate model for painting, hit testing and dragging. Preserve the finger-to-indicator offset so direct manipulation starts continuously. Test grabs at centers, edges and inactive tabs in both directions.

### N04 — P2: Moving vertically out of the bar still activates a tab [reproduced]

`lib/ui/nav_bar.dart:491` merely waits when movement is vertical; it does not cancel the pending tap. `_onUp` at line 522 always calls the original down-cell if `_drag` is false, regardless of distance or release position.

Pressed Favorites, moved **160 px upward** outside the bar and released: Favorites still activated. The raw `Listener` bypasses normal tap rejection unless the code implements it itself.

Fix: use a gesture recognizer with a deliberate tap/drag contract, or fully implement cancellation/slop/bounds. Moving away should cancel a tap. Test vertical, diagonal and out-of-bounds releases.

### N05 — P2: Canceled scrubs can fling into a distant tab [reproduced]

`lib/ui/nav_bar.dart:544` clears `_vIndex`, then calls `_release`; line 560 immediately replaces that zero with the old tracker's velocity and projects a destination. There is no distinct cancel policy.

Canceled a 30 px scrub from Library: the callback received **target 3**, velocity **11.6959 tabs/sec**. Cancellation is being interpreted as a high-speed release.

Fix: separate cancel from commit; stop using stale momentum on cancellation and settle to the agreed origin/current destination. Test system cancellation and interrupted pointer streams.

### N06 — P2: Canceling a held press leaves the bar compressed [reproduced]

For a non-drag cancellation, `_onCancel` changes spring targets but never calls `_wake`. If the held press has settled, `_tick` already stopped its ticker. The surface and pressed-icon animation retain their old values.

After holding until idle, canceling and waiting, surface x-scale remained **0.994**. Fix: clear every press state and repaint/restart settling on all exit paths, including cancel, visibility changes and selection-mode replacement.

### N07 — P2: A second finger takes ownership of the first press [reproduced]

`lib/ui/nav_bar.dart:475` overwrites `_pointer` on every pointer-down. There is no guard for an existing active pointer or pointer-button filter.

Held Library with finger one, touched Settings with finger two: releasing finger one did nothing; releasing finger two activated Settings. Fix: retain one gesture owner, ignore extra pointers, and test multi-touch during both press and drag. Secondary mouse-button handling also needs an explicit policy.

### N08 — P2: Focus can keep navigation hidden after the keyboard is gone [host-reproduced]

`lib/ui/library_shell.dart:104` tracks text focus; lines 739–742 hide the nav when either focus or keyboard inset is present. Focus is not equivalent to keyboard visibility. The comments around the build and `listBottomPadding` also disagree about whether the bar dims or disappears.

In the real-shell host diagnostic, focused Search then hid the test keyboard. Inset was **0**, text focus remained, and `nav.visible` remained **false**. This establishes the focus-only hide condition; native Android Back/IME behavior still needs device verification. A physical keyboard presents the same design concern.

Fix: define the desired keyboard behavior, provide a reliable dismissal/navigation path and avoid indefinite hiding solely because focus remains. Measure actual Android insets before replacing the current workaround. Test Back, IME dismissal, scroll dismissal and hardware keyboards.

### N09 — P2: RTL visual order and physical tap mapping disagree [reproduced]

`_icons` uses a direction-aware Row, while `_indexAt`, drag mapping and painter always count from the left. The pager itself supports RTL.

Under RTL, tapping the visible Favorites icon called **Search (1)**. Screen-reader activation uses its correct semantic callback, so physical and semantic activation disagree. Fix all coordinate conversions together or deliberately keep the entire component LTR if that is the explicit product policy. No current RTL localization claim is implied.

## Geometry and visual-system findings

### N10 — P2: Inner and outer pills have incompatible geometry [source-confirmed]

`lib/ui/nav_bar.dart:46` paints/clips the outer shape as an `RRect` stadium; line 60 paints the inner shape as `RSuperellipse`. These have different shoulder transitions. Using half-height corner radii does not make them the same curve family.

Inner height is 52 inside outer height 64: 6 px vertical clearance. Width is independently clamped to 54–76; outer end clearance consequently changes with viewport width:

| Logical viewport width | Outer bar width | Cell width | Inner width at rest | End-tab horizontal clearance | Vertical clearance |
| --- | --- | --- | --- | --- | --- |
| 320 | 280 | 68 | 54 | 11 | 6 |
| 390 | 350 | 85.5 | 71.5 | 11 | 6 |
| 411 | 371 | 90.75 | 76 | 11.375 | 6 |
| 460+ | 420 | 103 | 76 | 17.5 | 6 |

These are exact source-derived bounds, not measurements from a fresh screenshot. The center tabs naturally have different surrounding space from end tabs; matching every rectangular gap is not itself a design requirement. The defect is that curve family, width caps and perimeter clearance have no shared geometric contract.

During motion, width, height, center lead and trailing corner radii all vary independently. The final 2 px rectangular x-clamp does not prove clearance from the outer curved perimeter. Dynamic edge clipping remains a visual verification item, not a claimed reproduced defect.

Recommendation: retain the floating porcelain capsule, use one curve family for both shapes and derive inner dimensions/edge constraints from the outer contour. Start with a restrained nested stadium and stable resting proportions; validate Library and Settings ends as carefully as the middle tabs. A continuous-corner version is viable only if the outer contour changes with it. Do not tune unrelated radii by eye in isolation.

### N11 — P2: Indicator adds a second spring behind pager progress [source-confirmed; perceptual effect unverified]

`_onProgress` calls `_aim`; `_tick` then springs `_pos` toward the already-animated pager. The source claims progress is the single source of truth, but indicator position is a separately integrated follower. On content swipes, page and indicator can diverge; drag release switches from direct position tracking into that follower. The icon's active blend also follows `_pos`, while semantic selection follows `widget.selected`.

Recommendation: let position follow shared progress exactly; reserve independent animation for restrained stretch/press decoration. Test intermediate positions, reversal and rapid nonadjacent tab taps. Do not label the existing animation janky without temporal/device evidence.

### N12 — P3: Search badge has unclear meaning and weak selected-state visibility [source-confirmed]

`library_shell.dart:745` provides only `indexStatus.busy`; finished failures are not conveyed by this navbar signal. `_NavBadge` at line 934 uses a white dot for the active icon, even on the light gray selected pill. Its presence/meaning is excluded with all icon semantics, so the semantic label remains just Search.

Recommendation: distinguish indexing from attention-needed status without turning routine indexing into a notification alarm. Give useful status a semantic label and a contrasting treatment in light and dark mode. A visual contrast measurement is still required on the running app.

### N13 — P2: Tabs lack keyboard focus/activation behavior [source-confirmed]

`_icons` at line 691 supplies button semantics and semantic onTap, but no focusable controls, focus traversal, activation shortcuts or focus treatment. The outer `Listener` only handles pointers. Screen-reader labels are present and are worth preserving; that does not provide hardware-keyboard/D-pad operation.

Fix: use focusable action controls with visible focus, Enter/Space activation and deliberate traversal. Add tooltip labels if retaining icon-only destinations. Verify TalkBack and keyboard independently.

### N14 — P3: Badge animation bypasses reduced-motion handling [source-confirmed]

`_NavBadge` uses `Motion.badgeIn/badgeOut` directly for `AnimatedScale` and `AnimatedOpacity`; other navbar transitions use `Motion.time`. Reduced motion therefore does not consistently remove decorative badge animation. Fix through the existing motion preference rather than a new settings mechanism; test a changing badge under reduced motion.

## Three UX upgrades worth making with the fixes

1. **Make the capsule calm and readable.** Keep the app's porcelain/ink identity, coherent nested curves and immediate selection. Reduce the combination of directional droplet, center lead, width stretch, height shrink, whole-surface squash and icon blending. Add short labels or at least tooltips if testing shows icon ambiguity; label choice is a product decision, not a proven defect.
2. **Make selection an explicit temporary mode.** Keep actions local to the subject, add a clear Done/close control, announce the selected count and make every action reachable at large text. Back already clears selection; preserve that working escape path. Decide whether tab changes retain selection before implementing.
3. **Make navigation predictable while searching.** Define when the bar hides and returns; do not strand focused users. Consider having a repeated Search tap focus the query, while other repeated tabs retain the tested scroll/pop-to-top behavior. This is optional behavior and must be agreed before changing the existing consistent reselect rule.

## Coverage, regression plan and verification

Existing positive behavior: normal destination taps, same-tab pop/scroll-to-top, pager swipes/reversals, basic nav scrub, offscreen semantics isolation, stable destination keys, hidden-bar semantics suppression and ordinary tab touch-target coverage are implemented/tested. Review found no basis to discard these wholesale.

The existing nav scrub test accepts progress greater than .5 after 43 px of movement; it does not test continuity from the finger-down coordinate. Large-navigation coverage tests icon destinations but not the selection toolbar. Existing visual search flow unfocuses programmatically before tapping Favorites, so it cannot prove native keyboard-dismissal recovery. The diagnostic gaps explain how these issues coexist with a passing suite.

Verification performed on unchanged application source:

- `flutter analyze`: **No issues found**, 19.2s.
- `flutter test`: **222 passed**, 1m33s. This includes host visual tests; their preview output regenerated five PNGs that were already locally modified. They are not emulator evidence. Existing reference deletions and unrelated local artifacts were left untouched.
- `flutter test --no-pub D:\_ref\navbar-review-20261022\navbar_probe_test.dart --reporter expanded`: **9 diagnostic tests passed**, asserting current defective behavior, including combined real-shell selection/focus checks. Final log: `D:\_ref\navbar-review-20261022\diagnostics.log`. These external diagnostics are evidence, not committed fix regressions. Earlier diagnostic setup had a Flutter native-DLL lock during concurrent full-suite execution and a harness API argument error; serialized execution and correcting the harness resolved both. An initial shell probe also surfaced the actual toolbar overflow before the diagnostic explicitly collected that exception.
- Fresh emulator visual/motion QA, native Back/IME reproduction, physical-device performance and actual TalkBack operation: **not performed**. Baseline capture skipped as requested. No visual completion claimed.

Suggested implementation order: scope selection and restore action access; fix gesture ownership/cancellation and coordinate mapping; unify pill geometry; resolve keyboard/focus and input accessibility; then tune decoration/badge behavior. Convert the diagnostic scenarios into user-correct regression assertions when implementing. Validate the resulting geometry and real interactions on emulator-5554, with baseline capture still omitted if requested.

Official references used to check framework distinctions: [rounded superellipse geometry](https://api.flutter.dev/flutter/dart-ui/RSuperellipse-class.html), [raw pointers versus gestures](https://docs.flutter.dev/ui/interactivity/gestures), [Flutter focus behavior](https://docs.flutter.dev/ui/interactivity/focus). Findings above come from this repository and the described diagnostics; those references do not constitute testing of Studli.
