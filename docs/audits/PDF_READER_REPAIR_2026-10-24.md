# PDF reader repair — 2026-10-24

The nine findings in [the original review](PDF_READER_REVIEW_2026-10-24.md) have implementation fixes. Page numbers are typed directly in the reading toolbar; no page browser or dialog is required.

## Changes and root causes

| Review finding | Repair |
| --- | --- |
| Metadata changes cancel indexing | Extraction checks file identity, hash, deletion and storage generation. Metadata revisions no longer invalidate file content; successful extraction caches survive favorite/title edits. Replacement still clears cached extraction atomically. |
| Borrowed document can be disposed | `indexOpened` retains a `PdfDocumentRef` through `useDocument` for the entire extraction. |
| Chrome resizes the page during gestures | PDF bounds reserve stable header/footer space. Controls animate independently; opening the keyboard moves the toolbar without resizing the PDF. |
| Competing viewport animations | New input stops both pdfrx navigation/inertia and the custom spring. Page, fit, zoom and search navigation share coordinated movement. |
| Stale bookmark UI | Settings changes rebuild bookmark state immediately; queued writes read current settings and preserve rapid toggles. |
| OCR hits excluded from navigation | One ordered result list combines native occurrences with OCR-only matching pages, without duplicate native pages. Both searches use literal phrase matching. |
| Stale/expensive search | 250 ms typing debounce, epoch cancellation and chunked indexed reads. Native matches paint through per-page ranges. Index progress refreshes OCR results without moving the reading position; native query ownership prevents refresh from swallowing a new query. |
| Crowded, mixed controls | Toolbar: previous, directly editable page, total, next, fit and bookmark. Search replaces the header title and has its own match navigation. More contains the separate lazy page/bookmark browser and layout choice. |
| Redundant copy/failure surfaces | One recovery surface; shorter password/recovery labels; skeleton and duplicate metadata removed; document page shadows removed. |

No schema, package or platform configuration change. Existing owner edits and `Fresh REF` preserved.

## Verification

- `flutter analyze --no-pub`: 0 issues.
- `flutter test --no-pub`: 268/268 passed.
- Debug APK from `lib/main.dart` built successfully.
- Real SQLite regressions verify metadata edits during extraction and retained native-document lifetime after the viewer releases its listener.
- Toolbar widget coverage at 320 dp and 1.0/1.3/2.0 text scale verifies direct typing, keyboard Go, range validation and immediate bookmark state.
- Native harness `tool/audits/pdf_reader_verification.dart` passed on `emulator-5554`: stable constraints during chrome changes/drag, horizontal snap/reversal, double-tap zoom, zoomed pan, fit, direct page entry, bookmark browser, native plus OCR search, refresh preserving the reading position and a query interrupted by an indexing refresh. Final log: `02:29 +2: All tests passed!`.
- Independent source review checked lifecycle, async races and viewport/keyboard insets; no remaining must-fix finding in that reviewed scope.
- After final visual adjustments: analyzer 0 issues and targeted toolbar/regression tests 12/12 passed. The final normal-entrypoint APK built and installed successfully. Saved app data was restored from the pre-test archive; isolated preview data was removed. Display restored to 1080×2400 / 420 dpi / 1.0× with original dark system mode; animator duration setting remained unchanged (`null`).
- Final relaunch reached the original empty dark Library; inspected `screenshots/pdf-reader-final-restored.png`.

The native test binding retained stale display geometry after external resizing. Responsive visual QA therefore uses `tool/audits/pdf_reader_preview.dart`, a normal Flutter binding against the isolated fixture store. The native harness assertions remain valid at its original display size; resized test-binding captures are not acceptance evidence.

Inspected native captures: `screenshots/pdf-reader-final-light.png` (normal reader), `pdf-reader-final-320-130.png` (320 dp / 1.3×), `pdf-reader-final-320-200.png` (320 dp / 2×), `pdf-reader-final-direct-keyboard-200.png` (numeric keyboard and typed page), `pdf-reader-final-pages-200.png` (wrapped filters and flat thumbnails), `pdf-reader-final-bookmarks-dark-200.png` (saved-page filter), and `pdf-reader-final-dark-200.png` (dark reader). The 1.3× check caught a truncated Page label; the toolbar now splits above 1.23×. The 2× browser check caught a truncated Bookmarks filter; filters now wrap. Default thumbnail shadows and the PDF header's dark fade were removed after pixel inspection. Long document titles use ellipsis while navigation remains available.

## Copy review

Removed **9 redundant text roles**: header metadata subtitle, loading skeleton caption, page-sheet title/count subtitle, nested Go action, bookmark action text (icon retains semantics), repeated bookmark-page chips in search, mixed native/indexed summary, duplicate failure headline and duplicate recovery action. Repeated generated labels are counted once per role, not once per page. This is a removal count, not a net string-resource count.

Safety survivors: password privacy sentence (credential handling), incorrect-password feedback (recovery), cause/next-action file errors (recovery), page range validation (invalid navigation), loading/search/match status (changing state), and all control/tooltips/semantic labels (accessibility). No descriptive marketing/helper copy added.

## Limits

Native interaction correctness is verified. Physical-device frame budgets, large scanned-document stress and normal-speed recording review are not certified. This work makes no FPS claim.
