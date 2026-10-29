# Spinner wheel and B&W scanning — 2026-10-26

Implements the owner's corrections: replace finger Roulette entirely with a spinner board; add readable black-and-white document filtering and shadow cleanup. This supersedes the finger-mode design in the previous Tools upgrade. Emulator/ADB work and the baseline remain waived. No installation, dependency/schema change, permission change or modification of `Fresh REF`.

## Spinner

- One board, editable players, one Spin wheel action. Removed the finger listener, join timer, lock progress, finger/names mode switch and repeated roster. Names remain editable in a sheet, with existing 2–24-player / 32-grapheme limits and defaults ready to spin.
- Equal coloured sectors, a fixed pointer, paper/ink outlines, an axle and radial names. The painted board is a static repaint boundary; the animation rotates its layer rather than laying out all labels every frame. Full names remain available in the editor, accessible summary and result.
- One immutable `Random.secure()` draw determines the payer. Landing math aligns the centre of the selected sector with the pointer after five forward turns plus the remaining offset. A 3.6-second cubic deceleration presents that draw; it does not influence selection.
- Repeated taps cannot start a second draw. Background interruption finishes the same draw. Reduced motion resolves immediately. Resizing changes the board size without redrawing a payer. Landscape places controls beside the wheel; narrow/enlarged text wraps the editable player count safely.
- The hub's roulette mark is a wheel rather than dice. No extra explanatory paragraph or marketing copy.

## Research and scanner choice

Google documents that `BASE_WITH_FILTER` supplies filters such as grayscale/enhancement, while `FULL` adds ML cleaning. Its scanner overview explicitly includes removing shadows/stains. Studli previously selected BASE_WITH_FILTER to avoid aggressive cleaning; this request changes that choice to FULL so those cleanup controls are available. The SDK owns its capture/edit UI; its public configuration does not expose arbitrary preset selection. [Google scanner capabilities](https://developers.google.com/ml-kit/vision/doc-scanner), [Android integration](https://developers.google.com/ml-kit/vision/doc-scanner/android).

An explicit **Original / B&W** control in Studli's result view also processes the actual output PDF. It is not a preview-only grayscale tint and does not depend on the SDK selecting a particular filter. Local thresholds account for uneven lighting rather than using one global cutoff; this follows the adaptive-threshold principle described by [OpenCV's thresholding documentation](https://docs.opencv.org/4.13.0/d7/d4d/tutorial_py_thresholding.html). No OpenCV dependency or claim to reproduce CamScanner's proprietary processing was added.

## Actual B&W output

- Android's [PdfRenderer](https://developer.android.com/reference/android/graphics/pdf/PdfRenderer) renders scanner-owned pages on the existing worker. Each page is flattened over white and capped at a 3,000-pixel long edge / approximately six million pixels.
- The pure Kotlin `DocumentInk` processor computes luminance, maintains rolling local neighbourhood sums, and thresholds ink against local paper brightness. Output is packed into one bit per pixel: black ink or white paper. Transparent input is flattened to white; smooth grey paper gradients are removed in the synthetic tests.
- `ScanBinaryPdf` streams compressed 1-bit image pages into a PDF with original page dimensions and page order. It does not retain all page bitmaps in an Android PdfDocument. The job is capped at 200 pages and output size is guarded. Page/bitmap handles close after each page; partial output is deleted on failure.
- The completed output is reopened with Android PdfRenderer before publication. Save PDF, Share PDF and Save to subject use the selected receipt's actual file. PDF viewer drop shadows remain explicitly disabled.

## Original preservation and recovery

- Original means the PDF returned by Google's capture flow, before Studli's B&W pass. It is retained unchanged. It does not mean an unprocessed camera RAW image or undoing edits the user already accepted inside Google's scanner.
- The native receipt tracks current path, original path, filter, source timestamp, title and pages. Applying B&W commits a fresh file only after conversion/validation, then retires an old derived output. Switching to Original swaps back to the exact source bytes. Source timestamp/title remain stable, including legacy receipts.
- Receipt operations share the receipt lock. Publishing rechecks expected current/original identity, so a late result cannot replace a newer scan. Cleanup protects both retained files. New captures/discard own their normal replacement/deletion consequences.
- Preference commit failure restores every prior in-memory value. Post-commit orphan cleanup is deliberately best effort: a housekeeping error must not cause a caller to delete a newly committed PDF.
- Flutter reserves filter operations before awaiting native work, disables competing export/edit/filter controls, shows Applying filter, and preserves the previous preview on failure. A temporary PDF listener owns each asynchronous opening/reload so rapidly switching filters or leaving the page cannot orphan a late native document.
- B&W can erase faint marks, colour and embedded vector/text information. The optional help says to compare B&W with Original before saving faint handwriting. Existing library PDFs are not processed by this tool, and saved library copies are independent of the retained scan.

## Verification

Final command results are recorded below after completion.

Meaningful coverage includes:

- every wheel sector at multiple starting orientations, repeated spin taps, interrupted spins, reduced motion, editable names and narrow/large-text geometry;
- actual exported-path switching between Original/B&W, filter failure preserving Original, rename preservation and PDF shadows remaining disabled;
- shaded gradients, uniform grey paper, transparency, thin/faint strokes, solid black borders, tiny/non-byte-aligned images, streaming multi-page dimensions/xref offsets and incomplete writer rejection;
- exact Original bytes, source timestamp/title preservation, full preference rollback, stale filter rejection, dual-file cleanup protection, discard and legacy receipts;
- independent PDFium opening/rendering of the native writer's PDF, checking two page sizes and opaque black/white pixels. This catches malformed PDFs beyond string assertions.

Real-font desktop screenshots are under `build/spinner-scan/previews/`, including light/dark, 320 dp at 1.3×/2× and short landscape. The fixture/renderer probe image is `build/spinner-scan/binary-pdf-render.png`. Screenshots and tests supplement source review; they do not establish Android FPS, real camera shadow removal, handwriting fidelity, Google component acquisition or Activity/process/storage-fault behavior.

An independent design review identified original-retention, receipt-rollback and streaming-memory requirements. Its later code-review attempt was unavailable; a separate adversarial source pass checked the implementation and fixed post-commit cleanup risk and PDF-opening lifetime. No independent final code approval is claimed.

## Copy and limits

Eight previous visible text roles were removed: Fingers mode label, Names mode label, gesture instruction, joined count, locked count, Use names, Use fingers and repeated roster labels (generated repetitions counted once). Spin wheel/Spin again replace Draw actions. Original/B&W identify a real choice; Applying filter is changing status. Name validation, failure/recovery errors, destructive confirmations, faint-handwriting advice and accessibility labels remain for mistake prevention, data-loss protection or recovery.

No guarantee of identical CamScanner output, perfect removal of every shadow, or preservation of every faint stroke. The retained Original is the recovery path. Actual Android visual/temporal QA remains deferred under the owner's instruction.

## Closeout

- Focused Flutter behavior and desktop-render run: **27 passed**, exit 0 (`targeted3.log`).
- Independent PDFium native-writer decode/render probe: **1 passed**, exit 0 (`pdf-probe.log`), with correct page dimensions and opaque black/white pixels.
- `flutter analyze`: **0 issues**, exit 0 (`analyze.log`).
- Full `flutter test`: **352 passed**, exit 0, 2:07 (`full-tests.log`). Existing SVG metadata diagnostics did not fail the suite.
- Android `:app:testDebugUnitTest :app:assembleDebug --no-daemon`: **36 tests passed**, no failures/errors; build successful in 4:36 (`native-final.log`). This includes six DocumentInk/PDF tests and six receipt tests, alongside existing scanner/reminder/widget coverage. Native toolchain deprecation warnings remain unrelated to this change. APK not installed.
- `dart format --output=none --set-exit-if-changed` for the 15 relevant Dart sources/tests/harnesses: 0 changes; relevant `git diff --check` clean.

Initial focused failures exposed a constrained text row and offscreen landscape action; those were fixed rather than suppressing hit-test/overflow failures. Filter switching also exposed a pending PDF lifetime problem; a temporary load owner and bounded fixture cleanup now cover asynchronous completion. Final health results supersede those intermediate failures.
