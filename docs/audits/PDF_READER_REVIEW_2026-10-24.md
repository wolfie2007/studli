# PDF reader review — 24 October 2026

Implementation follow-up: [PDF_READER_REPAIR_2026-10-24.md](PDF_READER_REPAIR_2026-10-24.md). This review remains the historical defect record.

Scope: current working tree, including the owner's existing edits. Reviewed `ReaderPage`, native PDF rendering and search, SQLite settings/progress, indexing/extraction, lifecycle and navigation. No production implementation, schema, dependency or platform configuration changes were made. This is a review and a proposed repair order, not a redesigned reader release.

## Findings and repair order

### 1. P1 — Favoriting during extraction strands the indexing job

**Reproduced with real SQLite and a deterministically delayed extraction engine.** A PDF starts indexing, the user favorites it, and the active extraction completes. The favorite is saved, but the extraction job exits without committing its page and the material remains `indexing`. A later `kick()` cannot resume it. Foreground startup currently resets stranded indexing rows, so restarting the app can recover the queue; there is no in-session recovery.

`LibraryStore.updateItem` increments the material revision for favorite/title/details/subject changes (`lib/core/library_store.dart:1174`). `_page` rejects a job whose revision changed (`lib/core/indexer.dart:195`); `_run` catches cancellation without requeueing (`lib/core/indexer.dart:144`), while its selector accepts only `queued` rows (`lib/core/indexer.dart:129`).

**Repair:** distinguish document-content identity from metadata edits, or requeue safely when a still-current document's job is canceled. A favorite must not invalidate extracted content. Convert the observational probe into a desired-behavior regression test when fixed.

Evidence: `tool/audits/pdf_reader_backend_probe_test.dart` passes by asserting the *broken* state. This is reproduction evidence, not a correctness gate. It uses a fake extractor and does not certify native PDF/OCR behavior.

### 2. P1 — Background extraction borrows a document without retaining its lifetime

**Confirmed by source tracing; native close-during-extraction reproduction pending.** When a failed PDF opens successfully, `onViewerReady` starts `indexOpened(item, document)` without awaiting or retaining it (`lib/ui/reader_page.dart:1006`). `NativePdfExtractionEngine` holds that raw borrowed document (`lib/core/extraction_engine.dart:30`). Reader disposal does not cancel or await this job. The installed pdfrx reference releases/disposes its native document after its final listener leaves (`pdfrx-2.6.5/lib/src/pdf_document_ref.dart:467`). Closing the reader while this job extracts can invalidate its document underneath it and mark later extraction attempts failed.

**Repair:** retain the document with pdfrx's supported `useDocument` lifetime for the entire operation, or explicitly cancel and await extraction before releasing it. Test password-unlocked PDFs, closing immediately, replacing the file and reopening.

### 3. P2 — Hiding controls changes the PDF viewport during a gesture

`pdfStart` calls `readingInteraction` (`lib/ui/reader_page.dart:236`), which immediately hides chrome (`:327`). `AnimatedPadding` then changes the actual PDF's top and bottom constraints over 200 ms (`:1149`). In installed pdfrx, each view-size change recalculates layout/zoom metrics and schedules size-delegate adjustment (`pdf_viewer.dart:900–1003`). The gesture and layout adjustment therefore overlap.

**Repair:** keep document constraints stable while controls translate/fade as overlays. Preserve the document point under the user's finger, including the first scroll after opening, pinch start and reverse gestures. Avoid using viewport resizing as the control-hiding animation.

This code establishes repeated layout work, not a measured frame-budget violation. Emulator frame observations and physical-device profile measurements must remain distinct.

### 4. P2 — More than one animation system writes the PDF matrix

The custom spring's `viewportTick` writes `pdf.value` (`lib/ui/reader_page.dart:309`), but bookmark navigation (`:830`), next indexed result (`:365`) and native text search can independently launch pdfrx navigation animations. These paths do not consistently stop the custom spring. Conversely, `animateViewport` stops InteractiveViewer inertia (`:297`), while pdfrx's `goTo` owns a separate `_animController` (`pdfrx-2.6.5/lib/src/widgets/pdf_viewer.dart:2469`).

**Repair:** one coordinated viewport owner; explicit interruption when a new drag, pinch, page jump or search navigation begins. Test rapid alternation of zoom, navigation, search and direction changes. Perceived severity remains unprofiled.

### 5. P2 — Bookmark saves do not immediately update the controls

`bookmark()` changes settings but never rebuilds (`lib/ui/reader_page.dart:340`). The reader's global store listener ignores settings changes unless the storage generation changes (`:458`). Unlike favorite changes, bookmark changes do not emit an item notification. The stored bookmark can therefore be correct while the label, icon and saved-page list remain stale until another rebuild.

**Repair:** subscribe to the relevant bookmark state or update local state after a successful write; serialize rapid toggles. Verify add/remove feedback, reopening and switching documents.

### 6. P2 — OCR search hits disappear from next/previous navigation

`hasMatches`, `matchPosition` and `nextMatch` prefer native results whenever any exist (`lib/ui/reader_page.dart:347–367`). Indexed OCR pages are navigable only when there are no native matches. Mixed text/scanned PDFs can show OCR matching pages in the panel while Next/Previous cycles only embedded text. Matching semantics also disagree: native search receives the raw phrase (`:680`), whereas indexed matching accepts every normalized term as an unordered substring (`:681–702`).

**Repair:** one result model combining native occurrences and OCR page matches, deduplicated and ordered. State clearly when a scanned result locates a page without a highlight rectangle. Define consistent phrase/token behavior and test mixed PDFs.

### 7. P2 — Search retains stale results and repeats full indexed scans

Every text change starts `runFind` (`lib/ui/reader_page.dart:839`), including a batched scan of all indexed page text (`:688`). The native searcher independently waits 500 ms by default. Existing indexed matches are retained until the replacement scan finishes; old native matches also survive the debounce. The result buttons can therefore navigate a previous query while the field displays the new query. Epoch checks correctly reject reverse completions, but they do not make displayed state correspond to the current query or avoid all work already started.

**Repair:** one cancellable/debounced search session, explicit pending/empty/results states, current-query ownership for navigation and appropriate indexed query strategy. Measure large-document behavior before selecting a new backend.

### 8. P2 — Search, bookmarks and page navigation lack distinct homes

The Search button reveals a 220 dp list that begins with bookmark controls, then the find field, counts and results (`lib/ui/reader_page.dart:811`, `:1204`). The keyboard further reduces the document area. Four header actions compete with a two-line title (`:1278`). On wide screens the tools panel is always present regardless of `showFind` (`:1216`), so the search toggle does not control its visibility consistently.

The bottom dock shows disabled previous/next *match* buttons even outside search, a “Read at your pace” tagline, and a separate page button (`:1451`). Arrow icons can suggest page navigation while having a different function. The scroll thumb adds another page indicator (`:925`).

The normal-size emulator captures also show truncation of both title and subject/page subtitle while four actions occupy the header, and a pronounced gray halo around the PDF page. The reader leaves pdfrx's default `pageDropShadow` in place (installed `pdf_viewer_params.dart:54`: black54, blur 4, spread 2). This is a specific surface mismatch to address, not a reason to add more decoration.

**Repair:** title/back plus a small number of actions; page position as the normal dock's main control; search owns its field and match navigation; bookmarks have their own discoverable list. Use a scrollable page grid/scrubber for navigation, with numeric entry as an alternative. The current jump sheet leads with an autofocus numeric keyboard and only adjacent thumbnails (`:593`), adding friction to browsing a long document.

### 9. P3 — Reader copy and failure UI still need consolidation

Remove “Read at your pace” (two responsive code branches, one user-visible string). Remove duplicated subject/type/page metadata when the title and page control already provide the context. Failure states currently repeat a headline and recovery actions in the document surface and dock (`lib/ui/reader_page.dart:1031`, `:1080`). Keep one visible error and one primary recovery action.

Retain concise password privacy disclosure, wrong-password validation, file-recovery instructions and accessibility labels. They prevent privacy misunderstanding or failed recovery. No production strings were removed in this review: **0**.

## Proposed reader contract

- Opening shows a stable document area and honest loading/error state; controls do not promise a page before one exists.
- Dragging and pinching preserve finger-to-document alignment; controls move independently of the document's layout.
- A tap reveals/hides controls; accessible navigation retains a reachable equivalent.
- Normal reading shows page position and direct page navigation. Search alone introduces match counts and previous/next match actions.
- Bookmark toggles respond immediately and survive reopen. Search and bookmark access are independent.
- Favorite/title edits do not interrupt indexing. Closing or replacing a document safely ends or retains ongoing extraction.
- At 320 dp, large text and with the keyboard open, actions remain reachable and the page is not displaced by competing panels.

Repair order: indexing/lifetime correctness → viewport ownership and stable constraints → search consistency → reader controls/navigation → copy and surface polish. Retain the current renderer initially; the evidence does not justify a package migration as the first fix.

## Evidence and limitations

- Baseline `flutter analyze`: **0 issues**.
- Baseline full `flutter test`: **262/262 passed**. Existing tests do not cover the reproduced indexing defect.
- Focused backend observational probe: **1/1 passed**, reproducing stranded indexing.
- Current dependencies inspected locally: **pdfrx 2.6.5**, **pdfrx_engine 0.6.1**.
- Initial emulator screenshot: `screenshots/pdf-review-initial.png`; emulator was on an empty dark Library, not a PDF. Reader-specific captures and audit results are recorded below after the device run.
- Independent source review corroborated persistence, document-lifetime, search and gesture ownership findings. No production source was edited by that reviewer.

Observed on `emulator-5554` with the current-source audit build: viewport height changed from **656.8 dp to 914.3 dp** when controls hid; bookmark storage contained `[1]` while the UI still displayed **Bookmark page 1**; native search found one embedded occurrence of “Binary”; hiding the search panel retained that query and its active match navigation. The viewport samples confirm geometry changes, not smoothness or a particular dropped-frame count. This is a two-page synthetic PDF, not a large scanned textbook benchmark.

The first two device-audit attempts were interrupted around viewport/screenshot checks; the harness now uses bounded frame sampling and an explicit window for real-device captures. Initial build attempts also failed with Java's Unix-domain socket loopback error; setting a process-local temporary socket directory allowed the Android build, without changing Gradle or app settings. Repeated debug/emulator frame warnings are not physical-device release performance evidence.

### Completed device evidence

`flutter drive --driver=tool/audits/pdf_reader_review_driver.dart --target=tool/audits/pdf_reader_review.dart -d emulator-5554 --no-pub --host-vmservice-port=54132`: **exit 0, audit completed**. This observational test verifies the document opens, records current behavior and produces screenshots; it does not assert that the observed UX defects are fixed.

All six captures in `screenshots/pdf-reader-review/` were opened and inspected: `pdf-review-normal.png`, `pdf-review-hidden.png`, `pdf-review-find.png`, `pdf-review-bookmark.png`, `pdf-review-native-search.png`, `pdf-review-closed-search.png`. These cover a light reader at 1080×2400, about 411 dp wide, normal text, controls visible/hidden, bookmark tap, embedded text search/highlight and hiding search while keeping its results. The find/bookmark captures are visually unchanged after saving, corroborating missing immediate feedback. After a later rebuild, the saved bookmark adds a row and pushes the search field partly outside its fixed-height panel until scrolled.

**Narrow/large-text verification remains incomplete.** Android was set to 960×2100 at 480 dpi (320 dp), at 1.3× and 2.0× text; `screenshots/pdf-review-320-130.png` and `pdf-review-320-200.png` were captured through device screencap/pull and inspected. They show a cropped retained Flutter image after the integration screenshot surface was converted, not trustworthy evidence of newly laid-out Flutter content. Do not attribute that clipping to the production reader, or claim these images certify responsive layout. Repeat without the integration image surface, with real keyboard, light/dark, a long PDF and actual pinch/page-turn interactions. No normal-speed recording or physical-device profile was reviewed, so perceptual smoothness and 60/120 Hz frame budgets remain unverified.

Final static analysis after adding the audit sources: **0 issues**. The focused backend probe was rerun: **1 passed**. Audit sources pass `dart format --output=none --set-exit-if-changed`. Emulator display overrides were reset to **1080×2400 / 420 dpi / 1.0×**; the original installed APK was reinstalled successfully from its copy outside the repository. Relaunch encountered `SQLITE_BUSY` during startup and returned to onboarding; Skip was used to return toward the previously empty Library. This restoration/startup issue is separate from the isolated PDF audit and is not certified as resolved by the reader tests. No application data-clear command was used. No production copy was removed; retain password/privacy, validation, recovery and accessibility text for the safety reasons above.

Final restoration check: `screenshots/pdf-review-restored.png` was opened and inspected; the original app is back on its empty dark Library, matching the initial visible state. The transient startup lock is recorded without attributing it to the PDF changes (there were none).

Reference: [Flutter performance best practices](https://docs.flutter.dev/perf/best-practices) supports minimizing per-frame layout work and measuring expensive effects; it does not by itself prove this reader drops frames. API behavior was checked against the installed package source, rather than assuming current online docs match the pinned version.
