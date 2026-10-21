# Studli — Full App Audit (evidence-based)

**Started:** 2026-10-20
**Scope:** whole app (lib/, android/, tests, docs, running emulator)
**Phase:** audit & planning only — no app code changes in this phase.
**Device under test:** `emulator-5554`, 1080x2400 physical, override 411x891 @160dpi, installed `app.studylibrary.study_library` 1.0.0 (lastUpdate 2026-10-19 23:51).
**Second pass (2026-10-20):** G1-G7 re-tested live; a profile APK of the same code was installed for frame pacing (same package, data preserved).

---

## Coverage checklist

Status legend: `[ ]` not started · `[~]` in progress · `[x]` done · `[!]` blocked/limited

### 1. Visual bugs
- [x] App shell / cold launch (native splash theme limitation noted)
- [x] Library (bookshelf, header, nav) — dark "ink" cover bug found
- [x] Subject page (empty + populated, tabs) — duplicate add button
- [x] Reader (PDF chrome; image viewer code-reviewed only)
- [x] Note editor (checklist, toolbar)
- [x] Search (light + dark; highlight treatment)
- [x] Settings & appearance sheet
- [x] Import flow (live: 2 PDFs selected from DocumentsUI, saved, indexed, searched)
- [x] Backup pages (create, restore verify/merge/replace, picker)
- [x] Timetable pages (week, reminders, add-class entry)
- [~] Classroom sync pages (connect sheet; sign-in not completed)
- [~] Onboarding (code-reviewed; not run live to avoid wiping data)
- [x] Dark mode, large text (1.3), tablet (1280x800@200); landscape inconclusive

### 2. Backend, logic & performance
- [x] LibraryStore schema/queries/transactions
- [x] Indexer lifecycle
- [x] Search engine
- [x] Backup export/import (manifest/validation/restore)
- [~] Classroom sync subsystem (repository/controller reviewed, no live sync)
- [x] Timetable subsystem
- [x] Reader/PDF resource handling
- [x] Startup path (debug-build timing only)
- [x] Widget rebuild / animation cost (targeted review)

### 3. Animations, gestures & transitions
- [x] Motion token system & reduced motion
- [x] Route transitions (predictive back builder)
- [x] Nav bar lens / tab switching (same-tab bug)
- [x] Bookshelf drag/reorder (long-press double feedback)
- [~] Reader zoom/dismiss (PDF runtime; image code-reviewed)
- [x] Note checkbox / toolbar
- [x] Sheets & dialogs
- [x] Interruptibility, rapid input, haptics coupling (code paths)

### 4. UI quality
- [x] Typography scale & hierarchy (light + dark + 1.3x)
- [x] Spacing / layout grids
- [x] Empty states (found missing one)
- [x] Sheets, dialogs, menus
- [x] Components (buttons, chips, rows, cards)
- [x] Dark mode palette & contrast (ink-book failure)

### 5. UX quality
- [~] First-run / onboarding → first import (code-reviewed)
- [~] Import → read → annotate → find again (search/find verified; live import + annotation pass not exercised — see limitations)
- [x] Search & filters
- [x] Organization (subjects, favorites, bulk)
- [x] Settings, backup, restore, destructive flows
- [x] Loading/empty/error/offline states
- [x] Accessibility semantics, hit targets, text scaling
- [x] Back navigation / predictive back

### 6. Valuable product improvements
- [x] Reading/study workflow opportunities
- [x] Notes & capture opportunities
- [x] Organization & retrieval opportunities
- [x] Retention/continuity opportunities (widgets, reminders)
- [x] Explicit rejects (superficial ideas)

### 7. App-wide consistency
- [x] Terminology
- [x] Component/interaction patterns
- [x] Navigation & back behavior
- [x] Feedback & motion vocabulary
- [x] Typography/spacing tokens
- [x] Light/dark parity

### 8. Haptics & sound design
- [x] Existing haptic inventory
- [x] Haptic vocabulary + action inventory
- [x] Sound identity proposal
- [x] Sound action inventory
- [x] Silence / restraint rules
- [x] Settings, accessibility, platform integration

### 9. Second-pass coverage gaps (G1-G6 plus drift)
- [x] G1 Classroom sync edge cases - code traced + 7 focused tests pass; live Google account unavailable
- [x] G2 Reminder reliability - exact-alarm app-op, timezone change, reboot restore, force-stop
- [x] G3 Import/index/search - 40-page text PDF, 6-page image-only OCR PDF, 1000-page doc, live in-app search
- [x] G4 Nav blur cost / lite tier - profile build, full vs lite frame pacing, stale integration test
- [x] G5 Accessibility - TalkBack tree, hit targets, 200% text, token contrast
- [x] G6 Backup platform flags - installed APK manifest + `bmgr` runtime check
- [x] G7 Extra drift - test/doc staleness, full 86-test suite

---

## Findings

IDs: `V` visual bug · `L` logic/backend/performance · `M` motion/gesture · `U` UI quality · `X` UX · `P` product opportunity · `C` consistency · `H` haptics · `S` sound.
Priority: **P0** ship-blocker · **P1** high · **P2** medium · **P3** polish.
Status: **Confirmed** (seen on `emulator-5554` and/or in code) · **Needs verification** · **Recommendation**.

---

### 1. Visual bugs

#### V1 · Dark-mode “ink” subject cover becomes invisible · **P1** · Fixed (Session 35)
- **Evidence:** `screenshots/audit-dark-library.png`, `screenshots/audit-dark-library2.png` (subject *Advanced molecular biology…* renders as a near-white book with white title; light mode `screenshots/audit0.png` renders the same subject as a dark book with white title). Zoom: `screenshots/audit-dark-book-zoom.png`.
- **Root cause:** `SubjectBook` picks the artwork from `subject.cover` and hardcodes title colour as `paper` for `ink` covers (`lib/ui/subject_book.dart:22-27`). The artwork is then re-coloured by `StoryArt`’s `_StudliArtColorMapper`, which maps SVG ink `#191817` to `scheme.onSurface` — near-white in dark mode (`lib/ui/design.dart:462-466, 562-568`). Result: white title on a white book. DB confirms the subject’s `cover = 'ink'` (`library.db` `subjects` table).
- **Impact:** One of the three cover styles is unreadable in dark mode; a primary library surface loses its label.
- **Fix:** Make cover text colour theme-aware and derived from the rendered cover (or exempt `screen-09a-3/4/6` from the ink/surface remap and keep fixed book colours). Do not mix a hardcoded `paper` label with a theme-mapped cover.
- **Depends on:** cover-art strategy decision (fixed ink/paper vs fully themed).
- **Fixed (Session 35):** Chose the fixed-palette strategy. `StoryArt` gained `fixedColors`; the six cover assets keep their own ink/paper/orange colours in both themes, and the label colour is derived from the cover itself (ink cover → paper label, orange/paper covers → ink label). Verified on `emulator-5554` in light and dark.

#### V2 · All Subjects search returns a silent blank screen · **P1** · Fixed (Session 35)
- **Evidence:** `screenshots/audit-allsubjects-empty.png` (query “zzz”: only the field, then empty space).
- **Cause:** `_AllSubjectsPageState` filters with `.where(...)` and renders nothing when empty; there is no empty state and the field has no clear button (`lib/ui/library_shell.dart:1605-1650`).
- **Impact:** Dead end: no explanation, no way to reset short of manual delete.
- **Fix:** Add “No subjects match ‘query’” empty state plus a clear (×) affordance; optionally offer “Create subject”.
- **Fixed (Session 35):** The page now renders a real empty state (“No subject matches “zzz”.” + **Clear search**), a clear (×) button in the field, an “empty shelf” state with a **Create subject** action, and reloads when the library changes. Verified on `emulator-5554`.

#### V3 · “View all N subjects” always shown, even when all subjects are visible · **P2** · Fixed (Session 35)
- **Evidence:** `screenshots/audit-library-check2.png`, `screenshots/audit-dark-library.png` (6 subjects listed, footer still says “View all 6 subjects”).
- **Cause:** footer rendered whenever `subjects.isNotEmpty` (`lib/ui/library_shell.dart:1459-1486`).
- **Impact:** Implies hidden content, wastes a row, and leads to a page that repeats the same six books.
- **Fix:** Show only when the shelf is truncated (if truncation exists at all) or drop the row and rely on the shelf.
- **Fixed (Session 35), with a deliberate deviation:** dropping the row would have orphaned the All Subjects screen that V2 (P1) repairs, so the row was rewritten to state the action it performs — a search icon and **“Find a subject”** — instead of implying hidden subjects. The shelf still shows every subject.

#### V4 · Two identical “Add material” buttons on the subject page · **P2** · Fixed (Session 35)
- **Evidence:** `screenshots/audit-notes.png`, `screenshots/audit-add-sheet.png` (a `+` beside “Biology 2026” and another `+` in the app bar).
- **Cause:** `PageHeading(trailing: SketchButton(Sketch.add…))` (`lib/ui/library_shell.dart:2118-2125`) plus `AppBar.actions` add (`lib/ui/library_shell.dart:2349-2353`).
- **Impact:** Redundant affordance; app bar already hosts sort/manage.
- **Fix:** Keep the app-bar `+` (persistent while scrolling) and remove the heading one, or vice versa.
- **Fixed (Session 35):** The heading `+` was removed; the app bar keeps the single, always-visible add action. Verified on `emulator-5554`.

#### V5 · Backup page buries the primary action and hides that the file is unencrypted · **P2** · Fixed (Session 36)
- **Evidence:** `screenshots/audit-dark-backup.png`; copy at `lib/ui/backup_pages.dart:190`; encryption statement only buried in `PrivacyPage` (`lib/ui/settings_page.dart:932`).
- **Details:** “Choose location & back up” sits mid-page above a large void; copy repeats the app-bar title; “It is not cloud sync” is awkward; nothing on this screen says the archive is **not encrypted** even though it contains private notes/PDFs.
- **Fix:** Bottom-anchor the CTA; state “The backup file is not encrypted — keep it somewhere safe”; tighten subtitle copy.
- **Fixed (Session 36):** The primary action is pinned to the bottom of the screen instead of floating mid-page, the copy is tightened ("The file goes exactly where you put it. Studli never uploads it."), and two plain notices now say what the file is and is not: "The backup file is not encrypted." and "Android backup and device transfer are off."

#### V6 · Search results clip behind the floating nav bar and the bar rides above the keyboard · **P2** · Fixed (Session 36)
- **Evidence:** `screenshots/audit-search-results.png` (nav pill floats over the keyboard and over the second result), `screenshots/audit-dark-search.png` (last row cut behind the bar).
- **Cause:** `Scaffold(resizeToAvoidBottomInset: false)` with the nav positioned at `MediaQuery.viewInsetsOf(context).bottom` and content padded for the closed state only (`lib/ui/library_shell.dart:543-546, 631-645`).
- **Impact:** While typing, the nav bar consumes ~100 px and hides results; the last row is never fully reachable without extra scrolling.
- **Fix:** Hide/dim the nav while the search field has focus (or when `viewInsets.bottom > 0`), and add keyboard-aware bottom padding.
- **Fixed (Session 36):** The floating chrome steps aside while a text field has focus, so the nav no longer rides above the keyboard and covers the results being typed, and the lists pad themselves past the chrome and past a keyboard the platform reports as an inset. The window is resized for the keyboard on this device rather than reporting an inset, so the focus of a text field is the signal the shell uses. Consequence: switching tabs from the keyboard now needs the keyboard dismissed first; the visual test was updated to match.

#### V7 · Timetable room reads as a countdown · **P2** · Fixed (Session 37)
- **Evidence:** `screenshots/audit-timetable.png`, `screenshots/audit-dark-schedule.png` (“D-1 · Lecture”), produced at `lib/features/timetable/timetable_pages.dart:208-212`.
- **Impact:** “D-1” looks like “day − 1” rather than a room code; the schedule page also shows both the app-bar “Schedule” and heading “Your week.” (`timetable_pages.dart:67, 138`), and today is only marked in a section label, not on the row.
- **Fix:** Prefix room with “Room ” (and localise), keep a single page title, and give today’s section a subtle container emphasis.
- **Fixed (Session 37):** A room reads as a place everywhere it appears - "Room D-1", "Room Lab 2" - through one helper (`timetableRoomLabel`) used by the week list, the library strip and the reminders. Today's classes sit on a raised sheet, so the day you are in is the day you can find, and the page keeps one name: the app bar says "Schedule" and the heading carries the voice ("Your week."). Verified on `emulator-5554` and in `test/timetable_week_test.dart`.

#### V8 · Search highlight is a fixed light-theme sticker in dark mode · **P3** · Confirmed (accepted, not a contrast failure)
- **Evidence:** `screenshots/audit-dark-highlight-zoom.png` (dark ink text on a pale peach `#fbece5` pill over a near-black list) vs `screenshots/audit-search-results.png`.
- **Cause:** matched span colour hardcoded `ink` (`lib/ui/search_page.dart:874`) and `HighlightSweep` fill hardcoded `0xfffbece5` (`lib/ui/motion.dart:502`).
- **Impact:** Legible but glaring on OLED and stylistically detached; dark chrome otherwise uses theme tokens.
- **Fix:** Tokenise the highlight (e.g. accent at ~14-18 % over `surfaceContainerHighest`) and derive the matched text colour from the theme.

#### V9 · Cold-start window ignores the in-app Appearance setting · **P3** · Fixed (Session 36)
- **Evidence:** `screenshots/audit26.png`, `screenshots/audit47.png` (white launch screen while `settings.theme = "dark"` in `library.db`). Native theme exists (`android/app/src/main/res/values-night/styles.xml`) but follows the **system** night mode, not Studli’s saved theme.
- **Impact:** Users who chose dark in-app still get a bright flash at launch.
- **Fix:** Either mirror the selected theme into the launch window on resume/exit (PlatformBridge), or accept and document; at minimum verify in a release build because debug startup dominates the visible time.
- **Fixed (Session 36):** The app appearance is mirrored into the launch window (`PlatformBridge.setLaunchTheme`); the native side keeps it in SharedPreferences, paints the activity window and the splash exit frame in it, and picks a light or dark launch theme at start. The Android 12+ system splash itself is owned by the platform and still shows the system night mode on this API 35 emulator; the app window and the cold-launch screen follow the in-app choice from the first app frame.

---

### 2. Backend, logic & performance

#### L1 · Search runs expensive scans on the UI isolate · **P1** · Fixed (Session 35)
- **Evidence:** `SearchEngine.search` issues `LIKE` token queries plus a vocabulary scan of up to 2 000 rows and Levenshtein (`typoDistance`) across terms, all awaited on the UI isolate (`lib/core/search_engine.dart:32-54`); debounce is only 150 ms (`lib/ui/search_page.dart:134`) and every store change re-queues a run (`search_page.dart:93-102`).
- **Impact:** On large libraries typing can jank/freeze because DB work + O(vocab×terms) comparisons compete with the frame budget. `tokens` has no FTS index (schema in `library_store.dart:43-69`).
- **Fix:** Move query expansion/typo scoring to `Isolate.run` (pattern already used in `backup_service.dart:927`), or store a normalised token dictionary and prefix index; raise debounce to ~250 ms while typing.
- **Fixed (Session 35):** The typo scan (up to 2 000 vocabulary words per term) now runs in a worker isolate (`Isolate.run`) once the vocabulary is wide enough to be worth a hop; the database queries stay on the UI isolate because `sqflite` cannot be driven from a background isolate. The debounce is a 250 ms settle for both typing and field changes. Covered by a new test that searches a 300-word vocabulary.

#### L2 · Opening a subject shows an empty list until file stats finish · **P1** · Fixed (Session 35)
- **Evidence:** `screenshots/audit-dark-subject.png` (blank body ~1 s after tapping a subject, header already “48 items · 1 note”), list only appears in `audit-dark-subject2.png`.
- **Cause:** `LibraryStore.materials()` awaits `File.exists()` for every row on each load (`lib/core/library_store.dart:415-428`); the page has no skeleton for this phase.
- **Impact:** The library feels broken on first open; on slower storage this scales with item count.
- **Fix:** Return rows immediately (minus per-file stats), resolve existence lazily per visible row or cache it; add a skeleton/loader instead of an empty body.
- **Fixed (Session 35):** `materials()` takes `verifyFiles`; lists read the database only and probe the disk afterwards with `missingFileIds` (batched, 24 at a time), so the first frame never waits on storage. A quiet row skeleton covers the load, and a row whose file has gone shows “Unavailable · Tap to relink” once the probe returns. The import, search-index, image-viewer and deep-link paths use the same non-blocking read.

#### L3 · “Still need text indexing” never clears and disagrees with the nav badge · **P2** · Fixed (Session 36)
- **Evidence:** `count(pending: true)` includes `failed` (`lib/core/library_store.dart:439-445`) and the search copy promises titles are searchable meanwhile (`lib/ui/search_page.dart:578-584`); the nav badge uses `indexer.jobs.isNotEmpty` (`lib/ui/library_shell.dart:639`).
- **Impact:** Permanently failed items make a count that never drops, and “failed” users never see an actionable retry on that line.
- **Fix:** Split `queued`/`indexing` from `failed`; surface failed items with a retry entry point and a distinct message.
- **Fixed (Session 36):** "Pending" now means queued or indexing only. A failed item is counted separately, gets its own message and a Retry action, and can be requeued in one action (`LibraryStore.requeueFailed`). The nav badge and the search line read the same `IndexStatus`, so they can no longer disagree.

#### L4 · Reader error state is generic and its dock never leaves “Opening…” · **P1** · Fixed (Session 35)
- **Evidence:** `screenshots/audit-reader.png` (cancelled password → “This PDF could not open. The copy may be damaged. Choose the original file again.”; bottom dock still “Opening…”). Code: generic `errorBannerBuilder` (`lib/ui/reader_page.dart:848-863`) and `total == 0 → 'Opening…'` in both dock layouts (`reader_page.dart:1184-1186, 1233-1237`).
- **Impact:** A user who simply cancelled the password prompt is told their file is corrupt; the dock lies indefinitely, inviting taps on a dead control.
- **Fix:** Distinguish password-cancel/incorrect-password from corrupt/missing files; in an error state replace the dock with retry/relink actions. Consider a “document needs a password” persistent state.
- **Fixed (Session 35):** The reader keeps a small failure taxonomy (`password` vs `corrupt`). A cancelled prompt now reads “This PDF is locked. You closed the password prompt. Enter it to read this file.” instead of calling the file damaged, and the dock is replaced by a failure dock with **Enter password** / **Choose file again**. Retrying rebuilds the document reference (new key, new controller) so the engine asks for the password again. Verified on `emulator-5554` with the seeded “Protected lecture” PDF.

#### L5 · Indexer progress coalescing loses sibling notifications · **P3** · Fixed (Session 36)
- **Evidence:** `notifyProgress([String? materialId])` captures the first caller only inside a 300 ms timer (`lib/core/indexer.dart:27-35`), so other pages completing in the same window do not call `store.notifyItemChanged`.
- **Impact:** Rows/snippets can lag one tick behind the index; minor but avoidable.
- **Fix:** Notify per completion (the timer is only for throttling progress value) or queue ids.
- **Fixed (Session 36):** The throttled progress value still coalesces, but every finished item is now queued for its own row notification, so a sibling finishing in the same window is not lost.

#### L6 · Restore picker accepts any file type · **P2** · Fixed (Session 36)
- **Evidence:** `screenshots/audit-picker.png` shows Images/Audio/Videos/Documents tabs; `MainActivity.kt` sets `type = "*/*"` for backup picks and skips `EXTRA_MIME_TYPES` (`android/app/src/main/kotlin/…/MainActivity.kt:253-258`).
- **Impact:** Users can pick any file, then get a raw validation error after a copy/stage step.
- **Fix:** Set `application/zip` + `application/octet-stream` for backup picks, or filter in-app with a clear “That isn’t a Studli backup” message.
- **Fixed (Session 36):** The native restore picker now offers only archive types (zip, x-zip-compressed, octet-stream), and a file that is not a Studli backup is refused in plain words: "That is not a Studli backup. Choose a backup file created by Studli."

#### L7 · Backup archives are unencrypted by design · **P2** · Fixed (Session 37)
- **Evidence:** manifest writer stores plain JSON + files (`lib/core/backup_service.dart:110-124, 532-556`); Privacy page states “Backups are local, unencrypted files” (`lib/ui/settings_page.dart:932`).
- **Impact:** A backup of PDFs and personal notes can be read by anyone with the file.
- **Fix:** Offer optional passphrase encryption (age/AES-GCM) in the create-backup sheet; keep plain as an explicit, warned default.
- **Fixed (Session 36), warning half only:** The backup page now states plainly that the archive is not encrypted and who can read it, and the privacy page says the same. The optional passphrase encryption itself is still open: it needs an AEAD dependency and a new container format, which is a product decision rather than a copy fix.
- **Fixed (Session 37):** The encryption half is closed as well. The decision: **plain stays the default** (a backup nobody can open is worse than one anybody with the file can read) and **encryption is a deliberate switch** on the create-backup page, with the file name saying `-encrypted` and the risk notice changing to match. The container is new (`lib/core/backup_crypto.dart`): a header (magic, version, cipher, salt, base nonce, JSON with the KDF parameters, the size and the chunk count) followed by 1 MiB chunks, each AES-256-GCM encrypted with its own nonce and authenticated with the header and the chunk number as extra data. The key comes from the passphrase through PBKDF2-HMAC-SHA256 (100 000 rounds, a fresh salt per file). The plaintext of the container is the ordinary zip, so a plain and an encrypted backup restore through the same code. Restore asks for the passphrase before it opens anything, and says "That passphrase does not open this backup." when it is wrong. The AEAD is `cryptography` (pure Dart), so the app and the tests use one implementation. Covered by `test/backup_crypto_test.dart` (round trip over more than one chunk, wrong passphrase, changed bytes, changed header, short passphrase, and a service round trip).

#### L8 · Storage totals use two different scopes without saying so · **P3** · Fixed (Session 37)
- **Evidence:** `screenshots/audit-dark-settings.png` (“On this phone 622 KB” then “1.9 MB including search data and local working copies”).
- **Impact:** The larger number implies double storage; the wrap looks cramped.
- **Fix:** Label both scopes explicitly (“Library files” / “Total with search index & working copies”) or present as two aligned rows.
- **Fixed (Session 37):** Both numbers are named on the Settings card and on the Storage page: "Library files" (the copies of your PDFs, images and notes) and "With search index and working copies" (everything Studli keeps on this phone). Each number has its own line, so neither wraps. Verified on `emulator-5554` (`screenshots/s37-settings.png`).

#### L9 · `tokens` grow unbounded with no cleanup on item delete? · **P3** · Fixed (Session 37)
- Re-indexing replaces per-page tokens (`lib/core/indexer.dart:151-164`), but deletion paths for `tokens`/`pages` were not exhaustively traced. Recommend verifying cascade/finalisers for the search tables during the fix phase.
- **Fixed (Session 37):** Traced and closed. The tables do carry `ON DELETE CASCADE` and the database runs with `PRAGMA foreign_keys=ON`, so the rows go with their material - but only when the material row is really deleted, and a deleted material keeps its row for the ten second undo window. The trash was therefore emptied only at the next launch, so a long session kept the text of deleted material in the database. The store now empties the trash when the undo window has closed (`collect()`, called before a list is read) and sweeps any search row whose material is gone (`pruneSearchRows()`), which also covers a library written by a build without the cascade. Covered by `test/library_states_test.dart`.

---

### 3. Animations, gestures & transitions

#### M1 · Re-tapping the active Library tab can’t return to the shelf from a subject · **P1** · Fixed (Session 35)
- **Evidence:** Reproduced on device: with a subject open, tab tapping does nothing; `library_shell.dart` already implements pop-on-reselect (`select()` at `lib/ui/library_shell.dart:439-459`) but the nav bar suppresses the callback when the tapped index equals the selection (`lib/ui/nav_bar.dart:531-544`), emitting only a visual pulse.
- **Impact:** Standard “tap current tab to go up” gesture is dead; users must use the back arrow/gesture.
- **Fix:** Always call `onSelected(index)` (or add `onReselect`) and let `select()` decide: pop the library navigator, else scroll to top.
- **Fixed (Session 35):** `StudliNav` now always reports the tap; `select()` keeps the existing behaviour (pop the library stack to its root, else scroll the tab to the top). Verified on `emulator-5554`: re-tapping Library from inside a subject returns to the shelf.

#### M2 · Selection checkbox fires two light haptics; row tap toggles in silence · **P2** · Fixed (Session 35)
- **Evidence:** `PressScale` wraps the `Checkbox` directly and fires `Haptics.checkbox` on pointer up (`lib/ui/motion.dart:319-325`); `Checkbox.onChanged → onSelect` fires it again (`lib/ui/material_row.dart:53-57`, `lib/ui/library_shell.dart:2199-2215`). Tapping the row itself during selection calls `onOpen`, which toggles with **no** haptic.
- **Impact:** The same action buzzes twice or not at all depending on the hit target; feels imprecise.
- **Fix:** Own selection feedback in one place (the row/checkbox), remove the `child is Checkbox` heuristic, and give row-tap selection the same single feedback.
- **Fixed (Session 35):** The `PressScale` checkbox heuristic is gone; the control that owns the gesture owns the tick. `MaterialsList.toggleSelection` is the single path for both the checkbox and the row: the first pick is a **lift**, later toggles are a **tick**.

#### M3 · Long-press release fires two “pick up” haptics · **P2** · Fixed (Session 35)
- **Evidence:** `onReorderStart` fires `Haptics.pickUp` (`lib/ui/library_shell.dart:1352`); releasing without moving opens the subject sheet, which fires `Haptics.pickUp` again (`library_shell.dart:1189`). Observed: long press on a book opens the sheet (`screenshots/audit-longpress.png`).
- **Impact:** Two medium bumps for one gesture; plus `InkWell.onLongPress` (`lib/ui/subject_book.dart:83`) can add the platform long-press feedback depending on arena outcome.
- **Fix:** Fire pick-up once at gesture start and use a lighter release cue (or none) when the sheet opens.
- **Fixed (Session 35):** The release no longer buzzes; the sheet opens silently after the single lift at gesture start.

#### M4 · Tab switching and drag-crossing buzz despite a “tabs never buzz” vocabulary · **P3** · Fixed (Session 35)
- **Evidence:** `lib/ui/motion.dart:128-130` states frequent actions (taps, tabs, navigation) never buzz, yet `nav_bar.dart:520, 539` fires `selectionClick` on every tab change and on every tab boundary crossed while dragging.
- **Impact:** Noisy on multi-tab drags; contradicts the documented restraint.
- **Fix:** Either drop tab haptics or update the vocabulary; if kept, only on committed tab change, never per boundary during a drag.
- **Fixed (Session 35):** Tab haptics were dropped entirely — neither the tab press nor the drag boundary ticks, matching the documented vocabulary. The lens motion is the feedback.

#### M5 · Modal sheets are nearly indistinguishable from pages in dark mode · **P3** · Fixed (Session 37)
- **Evidence:** `screenshots/audit-large-text-library.png` (Classroom sheet over Settings; scrim invisible on `#201f1d`).
- **Impact:** Users lose the sense of a dismissible layer.
- **Fix:** Use a slightly lifted sheet surface plus a visible scrim/handle in dark mode.
- **Fixed (Session 37):** In dark mode a sheet (and a dialog) now sits on its own step above the page (`#2c2a27` on `#201f1d`) and the scrim behind it is strong enough to read as a layer you can dismiss. The light theme keeps the plain paper sheet. Verified on `emulator-5554` (`screenshots/s37-sheet.png`, `screenshots/s37-discard2.png`) and in `test/theme_test.dart`.

#### M6 · Note editor “Back” commits and “Done” commits — no discard path · **P2** · Fixed (Session 36)
- **Evidence:** `back()` persists the draft and saves the note when non-empty (`lib/ui/note_editor.dart:398-422`); `save()` does the same plus validation (`:432-460`); the app bar shows both a back arrow and “Done” (`:1194-1209`).
- **Impact:** “Back” conventionally discards; here it silently commits, and clearing an existing note can leave a stored draft that supersedes the original on next open (draft takes precedence in `load()`, `:323-355`).
- **Fix:** Make the model explicit: autosave with a “Saved/Draft” status and a single “Done”, or make Back discard (with a confirm when dirty) and keep “Done” as the commit.
- **Fixed (Session 36):** Back no longer commits silently. The editor keeps its draft and asks: "Keep editing" / "Discard changes" / "Save and close", and "Done" is the single commit. An empty note is never stored as a draft, so clearing a note can no longer shadow the saved one, and an emptied note offers to be deleted instead of being refused.

#### M7 · Shelf content can render blank after a live display-metric change · **P3** · Needs verification
- **Evidence:** After restoring `wm size`/`wm density` at runtime the Library showed header + “6 subjects” but no books until a scroll nudged relayout (`screenshots/audit-library-check.png` → `audit-library-check2.png`).
- **Impact:** Accessibility/display-size changes can leave the shelf empty until interaction.
- **Fix:** Verify with an in-app font-size change and a device rotation/resize; ensure the shelf future/relayout rebuilds on `MediaQuery` changes (the cup placement already branches on text scale at `library_shell.dart:1158`).

#### M8 · No observed interruptibility defects; reduced-motion path respected · **Pass**
- Springs are interruptible (`AnimationController` settle/zoom/paging in `motion_image_viewer.dart:209-260`; `MotionPager`), `Motion.reduced()` zeroes durations, and `DelayedLoader` avoids flashing loaders. Taps don’t await animations. Keep this standard when fixing M1-M3.

---

### 4. UI quality

#### U1 · Destructive and error styling is indistinguishable from body text · **P2** · Fixed (Session 36)
- **Evidence:** `colorScheme.error = fg` (`lib/ui/design.dart:37-38`), and `colorScheme.error` is what colours “Delete subject” (`lib/ui/library_shell.dart:1259-1272`) and input errors (`design.dart:135`).
- **Impact:** The most dangerous action in the app looks like every other row; validation errors have no conventional cue.
- **Fix:** Introduce a semantic destructive/error tone (can be a desaturated brick that fits the paper palette) or add explicit destructive treatment (label + icon + confirm); keep it consistent in light/dark.
- **Fixed (Session 36):** The theme has a real error and destructive tone (brick `#c0392b` in light, ember `#ff8a68` in dark) instead of body text. "Delete subject" and the other destructive rows wear it with their icon, and input errors use the same tone with a matching border.

#### U2 · Search results have no favourite or visible actions · **P2** · Fixed (Session 36)
- **Evidence:** `SearchResultCard` declares `onFavorite`/`onMore` but never renders the favourite; “more” is hidden behind a header long-press (`lib/ui/search_page.dart:967-1011`).
- **Impact:** The best retrieval surface can’t perform the most common organisation action, and long-press is undiscoverable.
- **Fix:** Add a star toggle and an overflow/“…” (or reuse `MaterialRow` actions) to result headers; long-press can remain as an accelerator.
- **Fixed (Session 36):** Every search result carries its own actions: a star toggle and an overflow button, both with their own labels for TalkBack. The long-press accelerator stays.

#### U3 · Empty states are inconsistent across panes · **P2** · Fixed (Session 37)
- **Evidence:** Search has a rich empty state (`search_page.dart:559-595`); All Subjects has none (`library_shell.dart:1630-1647`); Favorites filtered to zero shows the *unfiltered* “Keep the useful ones close / Star a file…” message with no clear button (`library_shell.dart:2245-2258`).
- **Impact:** The same “no results” situation yields three different experiences.
- **Fix:** One `EmptyState` pattern with query, reason and a reset action; distinguish “nothing yet” from “nothing matched”.
- **Fixed (Session 37):** There is one empty state now. It carries the reason (`nothing yet`, `nothing matched`, `failed`), names the query when there is one, and offers the way back: a "Clear search" button, a "Show all types" button, or a "Create a subject" / "Add material" invitation when nothing has arrived yet. The Favorites pane says which of its three situations it is in - nothing saved, a search that hid everything, or a type filter that hid everything - instead of showing the "star a file" invitation while a filter is active. Search, All Subjects, the subject page, the reader, the Classroom and the timetable all use the same shape. Verified on `emulator-5554` (`screenshots/s37-fav3.png`, `screenshots/s37-fav4.png`) and in `test/library_states_test.dart`.

#### U4 · Note toolbar is icon-only and mixes metaphors · **P3** · Fixed (Session 37)
- **Evidence:** `screenshots/audit-note-editor.png`; toolbar at `lib/ui/note_editor.dart:1098-1131` (text, checklist, marker, image, and a rotated arrow whose tooltip is “Hide keyboard”), while an “Edit note text” pill sits in the body (`:290-318`).
- **Impact:** Two entry points for text editing and one obscure icon; no visible labels on touch.
- **Fix:** Keep a consistent 3-4 icon tool dock with familiar glyphs, fold “Edit note text” into the toolbar, and use a real keyboard-dismiss icon/semantics.
- **Fixed (Session 37):** The tool dock is four tools with one meaning each - write, style, highlight, image - and the body's "Edit note text" pill is gone, so there is one way into the text. The checklist block lives in the style sheet next to the other blocks, so the separate checklist tool is no longer needed. The keyboard is put away with a word: while a text field holds the focus, the app bar says "Hide keyboard" (the focus, not the window inset, is the signal on this platform - V6). Verified on `emulator-5554` (`screenshots/s37-note3.png`) and in `test/note_editor_test.dart`.

#### U5 · Large text and tablet render acceptably; sheet can feel oversized · **P3** · Needs verification
- At `font_scale 1.3` Settings/Subject/Sheet content wraps without clipping (`screenshots/audit-large-text-library.png`); at 1280x800@200 the sheet is a 512 dp full-height card (`screenshots/audit-tablet.png`). Book shelf collapses to `ListTile` rows above the text-scale threshold (`subject_book.dart:21-59`) — good. Landscape could not be tested (emulator stayed portrait; app has no orientation lock in `AndroidManifest.xml`). Re-verify on a real tablet and in landscape.

---

### 5. UX quality

#### X1 · No import entry point from the Library or All Subjects · **P2** · Fixed (Session 36)
- **Evidence:** The Library `+` creates a **subject** (`lib/ui/library_shell.dart:1423-1427`); adding material exists only inside a subject (`library_shell.dart:2118-2125, 2349-2353`); All Subjects has no add action (`:1605-1650`). The add sheet additionally requires a target subject (`library_shell.dart:830-880`).
- **Impact:** “I just want to add a PDF” requires choosing/creating a subject first; extra steps for the most common first action.
- **Fix:** Offer “Add material” from Library (and a long-press on `+`), with an inline “new subject” option in the destination step.
- **Fixed (Session 36):** The Library add button and a new add action on the All Subjects page open a short chooser: "Add material" or "Create a subject". The destination step already offered "+ Create subject" inline.

#### X2 · No camera/scan capture for paper handouts · **P2** · Recommendation
- **Evidence:** Add sheet offers only Import PDFs, Photos & screenshots, Write a note, Import a folder (`screenshots/audit-add-sheet.png`, `lib/ui/library_shell.dart:843-862`). ML Kit text recognition is already a dependency (`lib/core/indexer.dart:6`).
- **Impact:** Students photograph whiteboards/handouts; today they must leave Studli, shoot, then import.
- **Fix:** Add “Scan document” using the platform camera with multi-shot → single PDF, then the existing import/index pipeline.

#### X3 · Restore flow uses internal jargon at the point of commitment · **P2** · Fixed (Session 36)
- **Evidence:** `screenshots/audit-restore-verify.png`, `audit-restore-replace.png`: “Import conflicting versions separately”, “keep the current version of an already known record”, “Distinct notes are kept. Matching subject names stay separate unless they share an origin.”
- **Impact:** Users can’t predict the result of a destructive replace/merge.
- **Fix:** Plain-language radio options with examples and an explicit consequence line (“This will delete all 50 current materials — back up first?”). The existing confirmation dialog (`backup_pages.dart:452-491`) is the right pattern; extend it to Merge when duplicates exist.
- **Fixed (Session 36):** The restore options are plain: "Add to this library" (what is missing is added) and "Use the backup instead" (the backup replaces what is there), with the consequence in words - "This deletes 50 current materials. Back up first if you want to keep them." The duplicate switches read "Keep both versions when they differ" and "Keep a second copy of files you already have".

#### X4 · Backup reminder/notification experience is split-brained · **P3** · Confirmed
- **Evidence:** Class reminders use a custom chime (`android/.../ClassReminder.kt:226-238`); backup reminders create a channel without a defined sound (`BackupReminder.kt:20`); there is no in-app notification preview or quiet-hours control; onboarding asks for notification permission at step 5 before any value.
- **Fix:** Unify notification channels/sounds (see S2), allow “Remind me every 1/3/6 months”, and defer the OS permission ask to the moment reminders are enabled.

#### X5 · Reader resume/continue affordance is thin · **P2** · Fixed (Session 37)
- **Evidence:** `store.setSetting('resumeItem', …)` is written on reader back (`lib/ui/reader_page.dart:448-452`) and the library restores the last subject; there is no “Continue reading” card.
- **Impact:** A study app’s strongest habit loop (resume the last page) is invisible.
- **Fix:** Surface a dismissible “Continue · title · page 12 of 40” row in the Library header (it already hosts `TimetableStrip`), and optionally a home-screen widget for last item.
- **Fixed (Session 37):** The Library header now carries the row: "Continue · <title> · page 12 of 40", with a dismiss button that puts it away for good. It follows a pointer of its own (`continueItem`), because the launch-time pointer (`resumeItem`) is spent as soon as the reader is closed; dismissing the card clears both, so the app stops reopening that file as well. The title gives way before the page number, so the place in the document is always readable. Verified on `emulator-5554` (`screenshots/s37-library2.png`) and in `test/library_states_test.dart`. The optional home-screen widget is still open.

#### X6 · Onboarding is long and asks for advanced setup before first value · **P3** · Recommendation
- **Evidence:** 8 steps: 4 intro slides → file pick → notifications → Classroom → subjects/profile (`lib/ui/onboarding.dart:65-146, 235-416`).
- **Impact:** Classroom and notification asks arrive before the user has read anything; skip paths exist (“Not now”, “Set up later”), so this is friction, not a block.
- **Fix:** Compress to intro + one “add your first material” step; move Classroom/notifications into Settings prompts after first import.

#### X7 · Search pending message can promise something that never resolves · **P2** · Fixed (Session 36)
- Duplicate of L3 from the user’s point of view; handle together.
- **Fixed (Session 36):** Closed with L3: the search line separates work in progress from work that failed, and the failed line carries a Retry.

#### X8 · First-run data is not representative for QA · **P3** · Confirmed
- Seeded library has 49 one-page 1 KB “PDF” stubs and the first six Biology rows are favourited (`library.db`), which masks empty-star and real-PDF states during visual QA. Recommend a dev-only seed reset so audits see mixed states.

---

### 6. Valuable product improvements

- **P1 · Global capture.** Add material from anywhere (X1) + camera scan (X2). This is the highest-leverage product change: it shortens “see it → keep it” to two taps.
- **P2 · Search as an action surface (U2).** Star, move, multi-select and open-exact-page directly from results; this turns search into the daily driver it already claims to be.
- **P3 · Continue-reading loop (X5).** A resume card plus an optional home-screen widget (`WidgetSync` and widget layouts already exist under `android/.../res/drawable/widget_*`).
- **P4 · Timetable photo/CSV import.** The AI-paste flow exists (`timetable_pages.dart:92-131`, `timetable_csv.dart`); adding direct CSV/photo import removes the “paste into an AI” indirection for students who already have a file.
- **P5 · Encryption + scheduled backups (L7).** “Keep a spare copy” becomes safe to recommend; add a monthly automatic backup to a chosen folder.
- **P6 · Reader study tools.** Confirm current annotation/highlight capability and, if thin, add page bookmarks, a “highlights” list per subject, and export of highlights/notes.
- **Rejected as superficial / off-brand (do not add):** study streaks or gamification, social feeds, cloud sync by default, an AI chat inside the reader, confetti, or decorative sound on every tap. They contradict the “quiet, local, tactile” promise in `PROJECT_STATE.md` and onboarding copy.

---

### 7. App-wide consistency

#### C1 · “Items”, “files” and “materials” are used interchangeably · **P2** · Fixed (Session 36)
- **Evidence:** subject subtitle “48 items · 1 note” (`library_shell.dart:2117`), bulk dialog “Delete 4 files? … removes their Studli copies” (`:2026-2029`), search “30+ materials found” (`search_page.dart:569`), empty states “Add material”/“No PDFs yet”.
- **Fix:** Pick one noun for a library row (“item” or “material”) and reserve “file” for the original on disk; update every string with the terminology sweep.
- **Fixed (Session 36):** One noun per library row. A row is a **material**; a **file** is the original on disk. The rule is documented on `MaterialItem`, and the strings across the shell, the subject book, the import page, the reader, the search page, the settings and Classroom now follow it.

#### C2 · Same-tab navigation behaviour differs per tab · **P2** · Fixed (Session 37)
- On Search/Favorites/Settings a second tap scrolls to top (`select()` at `library_shell.dart:451-458`); on Library it does nothing (M1). Also nav `onSelected` for the pager uses `commit`, while the bar uses `select` (`library_shell.dart:563, 638`) — two different meanings for one widget.
- **Fix:** One contract: reselect = go up if the tab has a stack, else scroll to top.
- **Fixed (Session 37):** One rule for every tab, and one name for each event. The shell now has three clearly named handlers: `tapTab` (a person tapped a destination - the tab you are on goes up: the Library pops back to the shelf, every other tab scrolls back to the top), `goToTab` (a link or a jump switched tabs) and `showTab` (the tab changed, so a swipe settled or a drag ended). The widgets say the same thing: `StudliNav.onTap` and `MotionPager.onSettled` replace two different `onSelected` callbacks that meant different things. Verified in `test/navigation_test.dart` (a flat tab scrolls back to the top, the Library pops back to the shelf).

#### C3 · Titles are duplicated or inconsistent between app bar and page heading · **P3** · Fixed (Session 37)
- “Schedule” / “Your week.” (`timetable_pages.dart:67, 138`), “Local backup” / “Keep a spare copy.” (`backup_pages.dart:525, 190`), “Settings” heading under a “Settings” surface, “About” / “A little about Studli.” Acceptable as a voice choice, but the timetable duplication reads as an error; standardise which surfaces get both.
- **Fixed (Session 37):** The rule is written down and the one page that broke it is fixed. A page has one name: the app bar carries it in small type ("Schedule", "Storage", "About"), and the big heading in the body carries the app's voice ("Your week.", "Space on this phone.", "A little about Studli.") and never repeats it. The schedule page's error state said "Schedule" under an app bar that already said "Schedule"; it now says "Your week.". The rule lives on `PageHeading` so the next page follows it.

#### C4 · Error vocabulary and colours · **P2** · Fixed (Session 36)
- `error = fg` (U1) plus the generic reader banner (L4) means “damaged” is used for unrelated failures. Consolidate on a small error taxonomy: permission, password, unsupported, missing, corrupt, network, with one visual style.
- **Fixed (Session 36):** One taxonomy, one visual style. `lib/core/app_failure.dart` names what can go wrong (permission, password, unsupported, missing, corrupt, network, unknown), the reader uses it, `readableError()` is built on it, and `FailureNotice` renders every failure the same way.

#### C5 · Light/dark parity gaps · **P1-P2** · Fixed (Session 36)
- Ink covers (V1), search highlight (V8), launch window (V9), and sheet scrim (M5). Everything else sampled (library, subject, settings, reader chrome, nav pill, sheets) held up in both themes at `screenshots/audit-dark-*`.
- **Fixed (Session 36):** The parity sweep is done. The snack bar and the other inverse surfaces follow the theme instead of staying on the light-mode ink, the launch window follows the app appearance (V9), and the error tone is defined once for both themes (U1). V8 stays accepted as it is.

#### C6 · Feedback vocabulary differs from documentation · **P3** · Fixed (Session 37)
- `motion.dart:128-130` promises restraint; nav and timetable buzz frequently (M4, H2). Reconcile code and doc.
- **Fixed (Session 37):** With M4 (no tab buzzes) and H3 (every buzz goes through `Haptics`, gated by the user's switch alone) closed, the code and the promise finally agree. The vocabulary in `motion.dart` now names its six moments - tick, lift, settle, favourite, selection, failure - and says plainly that frequent actions stay silent, which is what the app does. The timetable's day and time pickers are the one place a selection buzzes, and that is a deliberate selection, not a tap.

---

### 8. Haptics & sound design

#### H1 · Existing haptic inventory (audited)

| Action | Code path | Kind | Gate | Assessment |
|---|---|---|---|---|
| Tap a different bottom tab | `nav_bar.dart:539` | `selectionClick` | `MotionScope.haptics` | Frequent; violates stated vocabulary (M4) |
| Drag crosses a tab boundary | `nav_bar.dart:520` | `selectionClick` | same | Fires per boundary — noisy |
| Long-press/drag a subject (start) | `library_shell.dart:1352` | medium (`pickUp`) | `Haptics` | Correct kind |
| Release without moving (opens sheet) | `library_shell.dart:1189` | medium (`pickUp`) | `Haptics` | **Doubles** the start buzz (M3) |
| Subject drop after reorder | `library_shell.dart:1371` | light (`drop`) | `Haptics` | Good |
| Select checkbox in bulk mode | `motion.dart:322` + `library_shell.dart:2209` | light ×2 | `Haptics` | **Double** (M2) |
| Toggle note checklist item | `note_editor.dart:222` | light | `Haptics` | Single, correct |
| Star / unstar a file | `reader_page.dart:1365` | light | `Haptics` | Single, correct |
| Invalid input / reader error | `motion.dart:1413, 1424`, `reader_page.dart:1517` | `error` = two `vibrate()` 56 ms apart | `Haptics` | Reads as “buzz-buzz”; not a distinct error feel |
| Timetable edit/time picker | `timetable_pages.dart` (10 sites), `timetable_time_picker.dart` (5 sites) | `selectionClick` / one `lightImpact` | **None** | Bypasses the Haptics toggle and accessibility gate (H3) |

#### H2 · Proposed vocabulary (keep it to five feels)
1. **tick** (light) — checkbox, favourite, pick-up commit, successful save/import/backup. Already partially exists.
2. **lift** (medium) — start of a drag/long-press. One per gesture (M3).
3. **settle** (light) — drop/reorder end. Exists.
4. **warning** (medium, single firm “double-tap feel” without the 56 ms machine-gun) — destructive confirmations and recoverable errors.
5. **blocked** (heavy/error) — unrecoverable failure. Replace the current double-`vibrate()` with a single platform error pattern or two clearly distinct beats (not 56 ms).
- Remove tab/scroll ticks entirely (M4); reserve “tick” for semantic commits.

#### H3 · Haptics gating is both mislabelled and bypassable · **P1** · Fixed (Session 35)
- **Evidence:** `Haptics._fire` checks the user setting then `MediaQuery.accessibleNavigationOf` with the comment “Respect the system touch-feedback preference” (`lib/ui/motion.dart:142-145`). `accessibleNavigation` is not the system haptics/touch-sound preference. Additionally all `HapticFeedback.*` calls in `lib/features/timetable/**` bypass `Haptics` entirely, so turning Haptics **off** does not silence timetable/time-picker buzzes.
- **Fix:** Route every haptic through `Haptics`; keep the user toggle as the single gate plus reduced-motion; drop the `accessibleNavigation` misuse (or document it precisely as an accessibility-nav suppression).
- **Fixed (Session 35):** `Haptics` now gates on the user switch alone (the `accessibleNavigation` misuse is gone, so TalkBack users keep their haptics) and gained a `select` kind. Every timetable and time-picker buzz now goes through `Haptics`, so the in-app switch silences all of them.

#### S1 · Sound inventory (audited)
- **No app-authored interaction sounds.** Every tappable `InkWell`/`CheckboxListTile` plays the platform tap sound via `Feedback.forTap` when the OS “touch sounds” are enabled (verified in the Flutter SDK: `D:\SDK\flutter\packages\flutter\lib\src\widgets\feedback.dart:91-96`). So “the app is silent” is only true with touch sounds off.
- **One custom sound exists:** `android/app/src/main/res/raw/studli_chime.wav`, used only by class reminders (`ClassReminder.kt:226-238`).
- **Backup reminders** create their channel with no `setSound`, so they use the channel default (`BackupReminder.kt:20`) — inconsistent identity, and no in-app control.

#### S2 · Sound identity proposal
- **Positioning:** Studli is a quiet paper-object app; sound should be “ink and paper”, not “notifications”. Prefer **no interaction SFX** by default and keep the authored voice for reminders/confirmations only.
- **If sound is added (off by default):** one short paper “tick” (≤60 ms, soft transient, no pitch tail) for commit actions only — checklist tick, favourite set, import complete, backup complete. Never on taps, tabs, scroll, typing, page turns (page turns are the most misused sound in reading apps).
- **Notification sound:** keep `studli_chime.wav` for class reminders; give the backup channel the same (or an intentionally softer sibling) and expose it through a proper channel so DND/silent behaviour is honoured by the OS.
- **Settings:** add an “Interaction sounds” switch under App, default off, next to “Haptics”; document that system touch sounds are independent of the app.

#### S3 · Silence/restraint rules (proposed)
- Silence: all taps, tab changes, scrolling, typing, pinch/zoom, sheet drags, page turns, indexing progress.
- Haptic-only (no sound): checkboxes, favourites, drag start/drop, destructive confirms.
- Sound allowed: user-invoked completion (import/backup finish) and reminders only; never on error (avoid startling the user while studying).
- Respect: user Haptics/sound settings, `Motion.reduced`, and OS touch-sound/DND settings — none of which the current timetable haptics respect (H3).

---

### 9. Second-pass coverage findings (G1-G6 plus drift)

**Method.** The first pass left six areas code-reviewed only. This pass re-checked them against the running app, the installed APK, the live database, native alarm state, and the test suite. Device work used the profile build (not debug) for frame pacing. Where a live dependency was unavailable (Google account, OEM ROM, Doze), the limitation is stated rather than inferred.

#### G1 - Classroom sync (code + focused tests; no live Google account)

**CS1 - Duplicate remote files are marked "done" but never linked to the course subject - P2 - Fixed (Session 36).**
- **Evidence:** `ClassroomDiffEngine` classifies a remote file as a duplicate when its MD5 matches any local material (`sync_engine.dart:52-54`). `ClassroomSyncService.previewCourse` then calls `repository.saveDuplicate(item, duplicate)` (`sync_service.dart:93-95`), and that method only upserts the `remote_items` row with `status=done` and the existing `localDocId` (`sync_repository.dart:187-198`). Nothing writes the material into `course.subjectId` or copies/links it.
- **Impact:** If the same PDF was imported manually into another subject, the Classroom course subject stays empty for that file while the sync UI reports it as handled. The student sees a "complete" sync but cannot find the material in the course.
- **Fix:** When a duplicate is accepted for a course, either link the existing material to the course subject (many-to-many) or copy it and keep a provenance row; show "Already in <subject>" in the preview.
- **Fixed (Session 36):** A duplicate is no longer "done" while the course subject is empty. The remote row waits as pending, and the sync copies the material into the course subject (`LibraryStore.copyMaterial`) and links the row to that copy. The plan file count now includes the duplicates.

**CS2 - Connect/auth failures can strand the UI in "Connecting" and `invalid_grant` is not treated as a reconnect - P2 - Fixed (Session 36).**
- **Evidence:** `connect()` sets `phase = connecting` before `session.connect()` and `listCourses()` (`classroom_controller.dart:55-68`). `_guard` records the error but only changes phase when the error text contains `auth` or `reconnect` (`classroom_controller.dart:210-227`). A revoked/expired refresh token commonly surfaces as `invalid_grant`, which contains neither.
- **Impact:** A failed first connect leaves the page in the connecting state; an expired token can be shown as a generic failed file instead of prompting reconnect. The retry policy also refuses to retry non-`SyncHttpFailure` errors (`sync_engine.dart:80-86`).
- **Fix:** Restore the previous phase in `_guard` on failure (or move to `needsReconnect` for any auth-family error), and classify `invalid_grant`/401 explicitly in the client.
- **Fixed (Session 36):** A failed action puts the page back where it was instead of leaving it in "Connecting", and an auth-family failure (`invalid_grant`, 401, a revoked or expired token) moves it to `needsReconnect`. The Google session is now an interface, so the failure path is covered by a test.

**CS3 - Every preview re-hashes every local document - P2 - Fixed (Session 36).**
- **Evidence:** `localDocumentsByMd5` queries every material with a `fileId`, opens each file, and computes an MD5 across the whole stream (`sync_repository.dart:142-159`). It stops only after all requested digests are found.
- **Impact:** Preview latency grows with total library bytes, not with the handful of remote candidates. A multi-GB library makes every Classroom preview read the entire library before the user confirms.
- **Fix:** Persist a content hash per material at import/index time, query those hashes, and only hash the candidates whose sizes match.
- **Fixed (Session 36):** Each material keeps the hash Google Drive reports (schema v7), computed once at import. A preview reads the stored hashes and only hashes the files whose size could still match, caching the result, so the latency no longer grows with the size of the library.

**CS4 - Large Google Docs/Slides and admin-blocked files have no specific handling - P3 - Fixed (Session 37).**
- **Evidence:** Google Docs/Slides are exported as PDF through `files.export` (`google_classroom_clients.dart:262-267`); Drive caps that export at 10 MB. The service maps any error whose text contains `export` or `download` to `unavailable` (`sync_service.dart:163-171`). A 403 is retried only when the message contains `rate` (`sync_engine.dart:83-85`); an admin-blocked 403 is otherwise surfaced raw.
- **Impact:** A large Slides deck or a Workspace admin block gets a generic "Google Drive does not allow this file to be downloaded" row with no next step (open in Drive, ask admin).
- **Fix:** Pre-check Google-native sizes/limits, and map 403 `insufficientPermissions`/`adminPolicy` to an actionable message.
- **Fixed (Session 37):** Drive's own reason is now read out of the error body and named (`lib/features/classroom_sync/drive_failures.dart`): a document too large to export, a school that blocks downloads, a missing permission, a file that is gone, a rate limit, a service failure. Each one has a sentence that says what to do next ("Ask your teacher for a copy you can keep"), the failed row says it instead of a raw JSON body, and only a rate limit or a service failure is retried - a block would say the same thing next time. The size pre-check was **not** done on purpose: Drive reports the size of the source document, not of the exported PDF, so the export cap cannot be checked before the export; the refusal is mapped instead. Covered by `test/drive_failures_test.dart`.
- **Coverage note:** PPTX is still unsupported (only PDF/PNG/JPEG/WebP plus Google Docs/Slides-as-PDF are downloaded); the existing test suite asserts the same for DOCX. That is a product limitation, not a regression.

#### G2 - Class reminders (native alarm path)

**TR1 - Reminders keep their old absolute time after a timezone/DST change until the app is opened - P2 - Fixed (Session 36).**
- **Evidence:** The Dart side expands the timetable into absolute epochs once (`timetable_repository.dart:183-195`). On boot and on `TIMEZONE_CHANGED`/`TIME_SET`, the native receiver only re-arms the stored epochs (`ClassReminder.kt:44-47` and `94-101`); it never recomputes wall-clock times.
- **Device reproduction:** With alarms armed at 20:45 `Asia/Karachi`, `cmd alarm set-timezone Asia/Dubai` (app not opened) kept the same epoch; `dumpsys alarm` then displayed 19:45 - one hour early for a 21:00 class. Bringing the activity to the foreground re-armed 20:45 Dubai (correct), confirming the Dart recompute works only when the app runs.
- **Impact:** A traveller or a DST transition can get an hour-early/hour-late reminder; a missed reminder is possible if the shift lands wrong. Opening the app repairs it, so the window is "until next launch".
- **Fix:** Recompute on `TIMEZONE_CHANGED` (send local date/hour/minute and the term timezone, or have the receiver ask Dart), or treat the stored plan as wall-clock and rebuild epochs natively.
- **Fixed (Session 36):** Reminders keep their wall-clock time (the calendar day and the minute) beside the epoch, and the native receiver re-resolves them in the phone current timezone when the clock or the timezone changes. The class now fires at 20:45 wherever the phone is.

**TR2 - `USE_EXACT_ALARM` overrides a denied exact-alarm app-op; Google Play policy risk - P1 (release) - Fixed (Session 35).**
- **Evidence:** The manifest declares both permissions (`AndroidManifest.xml:5-6`). With `cmd appops set ... SCHEDULE_EXACT_ALARM deny`, `cmd appops get` reported `deny`, yet the alarms stayed exact (`exactAllowReason=policy_permission`, `flags=0x5`) because `dumpsys package` showed `USE_EXACT_ALARM: granted=true`.
- **Impact:** `USE_EXACT_ALARM` is restricted to apps whose core function is alarms/calendar; a study app declaring it can be rejected or forced to remove it. If it is removed without keeping the fallback, reminders would become inexact.
- **Status:** The Kotlin fallback to `setAndAllowWhileIdle` already exists (`ClassReminder.kt:135-144`), so removing `USE_EXACT_ALARM` is low-risk.
- **Fixed (Session 35):** `USE_EXACT_ALARM` was removed from `AndroidManifest.xml`; `SCHEDULE_EXACT_ALARM` (user-grantable) stays and `ClassReminder` keeps the inexact fallback for the case where the grant is missing.

**TR3 - Verified passes and remaining platform risks.**
- Exact alarms are actually exact (`RTC_WAKEUP`, `exactAllowReason=policy_permission`, app-op allow); `setExactAndAllowWhileIdle` is used on API 31+ when permitted.
- Reboot restore works: after boot the four alarms were re-armed with the stored plan. Delivery of `BOOT_COMPLETED` was delayed ~37 s on this emulator (112 ordered receivers), so early probes can miss it; this is emulator scheduling, not an app defect.
- `am force-stop` cancels alarms (OS behavior); `am kill` preserves them. OEM autostart/battery savers are still untested; the app only shows explanatory text, with no manufacturer-specific guidance.

#### G3 - Import, indexing, and search at size

**IM1 - Multi-page text and image-only scans import, index, and search correctly - Pass (device).**
- Imported through the system DocumentsUI picker (Share/SEND intent from shell was denied by content-URI permissions, a harness limitation).
- After both imports the live DB held 52 materials, 1,097 pages, 7,901 tokens. The 40-page text PDF produced 1,734 tokens; the 6-page image-only PDF produced 231 tokens and completed 6/6 pages.
- In-app search for `mitochondrial27` returned `studli-real-40p`, page 27 (`screenshots/audit-g3-search-real.png`). Search for `scannedquokka3` returned `studli-scanned-6p`, page 3, proving ML Kit OCR text is indexed and searchable (`screenshots/audit-g3-search-scanned.png`).
- The pre-existing 1,000-page fixture remains complete; page rows and the active DB generation matched the UI.

**IM2 - Search highlight drops trailing digits - P3 - Fixed (Session 37).**
- Query `scannedquokka3` returns the right page, but the orange highlight covers only `scannedquokka`; the final `3` is unhighlighted (`screenshots/audit-g3-search-scanned.png`). The token row itself is correct (`tokens` contains `scannedquokka3`), so this is a highlighter range bug rather than an index bug.
- **Fixed (Session 37):** Root cause found and fixed. The marker was measured with a `TextPainter` of its own, but the words are drawn by a `RichText`: the two lay the text out differently (the rendered text carries the ambient letter spacing, the standalone painter does not), so the line breaks drifted and the box for a match that ended at a line end stopped short - the last characters fell outside the marker, where the ink-coloured letters were invisible on the dark surface. The marker is now measured on the paragraph that draws the words (`HighlightSweep` reads the boxes from its `RenderParagraph`), so the marker and the text can never disagree. Verified on `emulator-5554` (`screenshots/s37-search2.png`: the marker now covers `scannedquokka3`, trailing digit included) and in `test/highlight_test.dart`, which also pins the old short measurement.

**IM3 - Not exercised:** batch import of the 150-file fixture set and files above the 10 MB export threshold; those remain harness-only assets.

#### G4 - Nav blur and "Lighter effects"

**NB1 - Lite mode is manual and showed no measurable frame-pacing win on this emulator - P3 - Measured.**
- **Code:** The floating chrome is in-app: a `BackdropFilter` with `sigma 20` plus hand-drawn shadow (`nav_bar.dart:198-239`); lite mode skips the blur and lowers the shadow (`nav_bar.dart:211-239`). The switch is the only control (`settings_page.dart:270-274`), read at startup (`main.dart:124`); there is no low-end-device detection.
- **Measurement:** Profile APK (`flutter build apk --profile --target-platform android-x64`) installed; `dumpsys gfxinfo` reports 0 frames under Impeller, so frame deltas were read from the BLAST SurfaceFlinger layer. Eight tab switches at 700 ms:
  - full: 127 frames / 3.42 s, median 19.9 ms, p90 35.7 ms, 91/126 deltas >16.7 ms, 6 >50 ms;
  - lite: 127 frames / 3.37 s, median 19.7 ms, p90 37.9 ms, 83/126 >16.7 ms, 6 >50 ms.
- **Interpretation:** The emulator GPU and the ~20 ms baseline dominate; the blur is not provably the bottleneck here, and no real-device claim can be made from these numbers. The lite path is a legitimate escape hatch, but it should not be advertised as a measured speed-up.
- **Recommendation:** Keep the manual switch, and only add auto-lite after profiling a low-end physical device.

**NB2 - The integration test targets a key that no longer exists - P3 - Fixed (Session 37).**
- `integration_test/accessibility_motion_test.dart:43,50,75` call `find.byKey(const ValueKey('nav-0'))`; `nav_bar.dart` only defines `ValueKey('tabs')` and `ValueKey('selection')` (`nav_bar.dart:628-634`). The test also assumes native TalkBack and font scale 2.0 are already enabled. It is excluded from `flutter test`, so the suite stays green while this test is stale.
- **Fix:** Use the semantics label or add a stable key to the nav destinations, and set up the accessibility preconditions in the test.
- **Fixed (Session 37):** The nav destinations carry a stable key each (`nav-0` … `nav-3`), so the test points at a tab instead of guessing at the semantics tree. The test now sets up its own preconditions - it turns native navigation on and the font scale to 2.0 through the platform dispatcher and clears them again afterwards - instead of hoping the device is already in that state. The suite's own check for the four destinations moved to the same key (`test/navigation_test.dart`).

#### G5 - TalkBack, hit targets, contrast, large text

**AX1 - Navigation is exposed correctly to TalkBack - Pass (device).**
- With TalkBack bound, `uiautomator` reported four named buttons: `Library`, `Search`, `Favorites`, `Settings`, each `91x64` dp at 411x891; Back is `56x56` dp. All are `clickable=true`.
- Camera/back/sort/manage/add actions and list rows expose content descriptions; list rows announce title, type, pages, and size. The previously reported semantics work is therefore real, not just code-level.

**AX2 - The subject header is one 411x240 dp button whose label repeats "Add material" - P2 - Fixed (Session 36).**
- The dump shows a single button spanning `[0,80][411,320]` with `content-desc="Advanced molecular biology...\n4 items\nAdd material"`, plus a nested `Add material` button. TalkBack announces the add action twice and treats a huge reading area as one control.
- **Fix:** Keep the header as text/heading semantics, and leave `Add material` only on the real button (or exclude the inner action from the header label).
- **Fixed (Session 36):** The giant header button is gone: the subject header is a plain heading (a `Semantics` header) and "Add material" is announced once, on the real button. Verified with a uiautomator dump of the subject page.

**AX3 - Light-mode muted text on raised containers is 4.30:1 - P3 - Fixed (Session 37).**
- `onSurfaceVariant` `#77746f` on `surfaceContainerHighest` `#f7f6f2` is 4.30:1 (`design.dart:29,43-45`), below AA 4.5:1 for normal text. It affects hints such as "Search this subject" in light mode. The same muted color on paper is 4.62:1 (pass), and all dark-mode text pairs pass (6.29-14.61:1).
- **Fix:** Darken the light muted token slightly (or use `onSurface` for hint text at normal size).
- **Fixed (Session 37):** The light muted tone is now `#6f6c65`: 4.84:1 on the raised container and 5.20:1 on paper, so a hint on a field is readable in both. The dark tone was already clear and was left alone. The contrast is computed from the theme tokens in `test/theme_test.dart`, so the token cannot drift back below AA unnoticed.

**AX4 - 200% text survives without clipping - Pass with expected truncation.**
- At `font_scale 2.0` the nav labels, tabs, search field, and header remain readable; long material titles ellipsize (`studli-scanned-...`) and metadata wraps. The floating nav overlays the last visible row, but the list scrolls, so this is the documented floating-chrome trade-off, not new clipping (`screenshots/audit-g5-font200.png`).

#### G6 - Platform backup and restore

**BK1 - Platform backup and device transfer are fully disabled; the only backup is the unencrypted in-app archive - P2 - Fixed (Session 36).**
- The installed APK declares `allowBackup=false`, `fullBackupContent=false`, and `dataExtractionRules` excluding root/file/database/sharedpref/external for both cloud backup and device transfer (`AndroidManifest.xml:11-13`; `res/xml/data_extraction_rules.xml`). `aapt2 dump xmltree` on the pulled base APK confirmed the same flags.
- `adb shell bmgr backupnow app.studylibrary.study_library` returned "Backup is not allowed", matching the manifest.
- **Impact:** There is no partial-restore risk (nothing is backed up), but a lost/replaced device or an uninstall loses the library unless the user made an in-app backup. That archive is unencrypted (L7), so the only safety net is also the only plaintext copy.
- **Recommendation:** State this plainly on the Backup page, keep the reminder on by default for new users, and prioritise optional encryption (L7).
- **Fixed (Session 36):** The backup page now says it plainly: "Android backup and device transfer are off. Studli is never copied by the system, so a lost or replaced phone loses the library unless you make a backup here." The privacy page says the same.

#### G7 - Extra drift found while re-testing

- Full `flutter test` suite: **86/86 pass**, including the visual/reader tests; `test/classroom_sync_test.dart`: **7/7 pass**. The passing suite does not cover CS2/CS3 (auth failure and dedupe cost) or the native timezone path.
- `integration_test/accessibility_motion_test.dart` is stale (NB2) and excluded from the 86.
- The existing README/PROJECT_STATE/preview-doc conflicts noted in the first pass remain.

---

## Priority fix plan

**Progress:** Session 35 closed 13 items - M1, V1, V2, V3, V4, L4, L1, L2, H3, M2, M3, M4, TR2. Session 36 closed 22 more - U1, C4, L3, X7, V6, U2, C1, X1, M6, X3, L6, V5, L7 (warning half), BK1, AX2, TR1, CS1, CS2, CS3, L5, C5, V9. Session 37 closed 15 more - U3, C2, V7, X5, L7 (the encryption half), AX3, L8, L9, M5, U4, IM2, NB2, CS4, C3, C6. Each closed item is marked **Fixed (Session 35)**, **Fixed (Session 36)** or **Fixed (Session 37)** in its section with a note on what shipped. Everything below is still open.

### P0 — none found
No crash, data-loss or total-blocker defect was reproduced. Restore/replace is guarded by a confirmation and archive validation (`backup_service.dart:635-695`), and failed flows retain the original library.

### P1 — next sprint (correctness + trust)
1. ~~**M1** same-tab reselect → pop/scroll (tiny change, high visibility).~~ **Done (Session 35).**
2. ~~**V1** dark-mode ink cover contrast.~~ **Done (Session 35).**
3. ~~**V2** All Subjects empty state + clear.~~ **Done (Session 35).**
4. ~~**L4** reader error taxonomy + dock state (stop “Opening…” lies; fix password-cancel message).~~ **Done (Session 35).**
5. ~~**L1** move search scoring off the UI isolate + raise debounce.~~ **Done (Session 35).**
6. ~~**L2** stop blocking subject render on `File.exists()`; add a list skeleton.~~ **Done (Session 35).**
7. ~~**H3** route all haptics through `Haptics`; fix gating.~~ **Done (Session 35).**
8. ~~**C5** dark/light parity sweep once V1/V8/V9 decisions are made.~~ **Done (Session 36)** (V8 stays accepted as-is; the V9 system-splash limit is recorded in the item).
9. ~~**TR2** remove `USE_EXACT_ALARM` before Play submission; keep the existing inexact fallback.~~ **Done (Session 35).**

### P2 — following sprint (quality + retention)
1. ~~**V4/V3** remove duplicate add + redundant “View all”.~~ **Done (Session 35), with a documented deviation on V3.**
2. ~~**U1/C4** destructive + error semantics.~~ **Done (Session 36).**
3. ~~**U2** search result actions.~~ **Done (Session 36).** **X1** global capture entry point: **Done (Session 36).** **X2** camera scan: still open (needs the platform camera).
4. ~~**L6** restore picker filter.~~ **Done (Session 36).** ~~**V5** backup-page risks and layout.~~ **Done (Session 36).** **L7** optional passphrase encryption: warning half **Done (Session 36)**, the encryption itself **Done (Session 37)** (AES-256-GCM container; plain stays the default).
5. ~~**L3/X7** index status split (queued vs failed) with retry.~~ **Done (Session 36).**
6. ~~**M2/M3** single haptic per checkbox/drag; add row-tap feedback.~~ **Done (Session 35).**
7. ~~**M6** note-editor commit model.~~ **Done (Session 36).**
8. ~~**X3** restore copy in plain language.~~ **Done (Session 36).**
9. ~~**C1** terminology sweep (item/material/file).~~ **Done (Session 36).**
10. ~~**V6** hide nav while typing.~~ **Done (Session 36).**
11. ~~**CS1** link or copy MD5 duplicates into the synced course subject.~~ **Done (Session 36).**
12. ~~**CS2** restore phase on connect failure; map invalid_grant/401 to needsReconnect.~~ **Done (Session 36).**
13. ~~**CS3** persist material content hashes instead of re-hashing the library on every preview.~~ **Done (Session 36).**
14. ~~**TR1** recompute reminder epochs on TIMEZONE_CHANGED (or store wall-clock fields).~~ **Done (Session 36).**
15. ~~**AX2** remove the giant header-button semantics that repeats the add action.~~ **Done (Session 36).**
16. ~~**BK1** state clearly that platform backup/transfer is off and only the in-app archive exists.~~ **Done (Session 36).**
17. ~~**U3** one empty-state pattern (query, reason, reset).~~ **Done (Session 37).**
18. ~~**C2** one reselect contract across the tabs.~~ **Done (Session 37).**
19. ~~**V7** room reads as a place, one page title, today is lifted.~~ **Done (Session 37).**
20. ~~**X5** continue-reading row in the Library header.~~ **Done (Session 37)** (the optional home-screen widget is still open).

### P3 — polish backlog
~~V7~~ **(done, Session 37)**, V8, ~~V9~~ **(done, Session 36, with the platform-splash limit recorded)**, ~~L5~~ **(done, Session 36)**, ~~L8~~ **(done, Session 37)**, ~~L9~~ **(done, Session 37)**, ~~M4~~ **(done, Session 35)**, ~~M5~~ **(done, Session 37)**, M7, ~~U3~~ **(done, Session 37)**, ~~U4~~ **(done, Session 37)**, X4, X6, X8, ~~C3~~ **(done, Session 37)**, ~~C6~~ **(done, Session 37)**, S2/S3 implementation.

Second pass: ~~**CS4**~~ **(done, Session 37)**, ~~**NB2**~~ **(done, Session 37)**, ~~**AX3**~~ **(done, Session 37)**, ~~**IM2**~~ **(done, Session 37)**. Add **NB1** auto-lite only after profiling a low-end physical device.

**Suggested sequencing rationale:** fix interaction dead-ends and dark-mode/reader correctness first (M1, V1, V2, L4) because they undermine trust in existing features; then performance (L1, L2) before adding capture features (X1, X2) that will increase library size and make the search/render costs worse.

---

## Research links

- Flutter tap feedback source (proves `Feedback.forTap` platform click): https://api.flutter.dev/flutter/material/Feedback-class.html and `D:\SDK\flutter\packages\flutter\lib\src\widgets\feedback.dart`
- Android haptics design principles (system touch feedback, restraint): https://developer.android.com/develop/ui/views/haptics/haptics-principles
- Android notification channels & sound/DND behaviour: https://developer.android.com/develop/ui/views/notifications/channels
- Apple HIG — Playing haptics (vocabulary, restraint): https://developer.apple.com/design/human-interface-guidelines/playing-haptics
- Flutter `ColorMapper` for SVG theming (root of V1): https://pub.dev/documentation/flutter_svg/latest/flutter_svg/ColorMapper-class.html
- Project references: `PROJECT_STATE.md`, `STUDLI_FEEL_AUDIT_AND_UPGRADE_PLAN.md`, `README.md` (README’s “UI rejected” status conflicts with `PROJECT_STATE.md`; treat as stale docs to reconcile).

---

## Inspection limitations

- **Debug build.** The installed package is a debug/JIT build, so cold start (~5-8 s) and some first-open jank are not representative; treat startup timings as directional and re-measure with a release build.
- **PDF content.** The second pass imported a 40-page searchable PDF, a 6-page image-only PDF (ML Kit OCR), and used the existing 1,000-page fixture. Annotation/zoom were still exercised only on stubs/code; batch import of 150 files and files above the Drive 10 MB export cap were not run.
- **Image viewer.** No image material exists in the seeded library; `ImageViewerPage`/`MotionImageViewer` were reviewed in code only, not visually verified.
- **Classroom sync.** Connection requires a Google account and network; the connect sheet, diff engine, repository, controller, and 7 focused tests were reviewed/run, but no live Classroom account or admin-blocked tenant was available.
- **Reminders.** Exact-alarm placement, app-op fallback, timezone change, boot restore, and force-stop were tested on the emulator. Doze/idle delivery and OEM autostart (Xiaomi/Infinix/Tecno) were not reproducible here; the OEM warning is copy-only.
- **Performance.** Frame pacing was measured on a profile build via the BLAST layer because Impeller makes `dumpsys gfxinfo` report 0 frames. The AVD's ~20 ms baseline and host GPU are not representative of a physical phone; the full-vs-lite comparison is directional only.
- **Accessibility.** TalkBack was enabled/disabled through secure settings and the resulting tree was dumped; contrast ratios were computed from the theme tokens, not sampled from anti-aliased pixels.
- **Backup.** `bmgr backupnow` confirmed platform backup is disabled; an actual device-to-device transfer was not performed (nothing is eligible to transfer).
- **Onboarding.** Not run live to avoid clearing the seeded library (no throwaway profile). Reviewed via `lib/ui/onboarding.dart` and `docs/studli-previews/onboarding.png`.
- **Landscape.** `wm size`/rotation changes did not rotate the Flutter window on this emulator; landscape remains untested. Tablet was approximated with `wm size 1280x800` + `wm density 200` (`screenshots/audit-tablet.png`) and then reset to 411x891 @160.
- **Device.** Single AVD (`emulator-5554`); no real-device haptics/audio verification, so haptic findings are code-confirmed, not felt.
- **Haptics/sound capture.** Not measurable through screenshots; all haptic/sound claims are traced to code paths and SDK sources.
- **Emulator availability.** `emulator-5554` was restarted for the second pass. The live import → index → search path is now exercised; the image-viewer, reader-annotation, Doze, OEM-kill, and live-Classroom checks remain open. A profile APK was installed over the debug build (same package, app data preserved), so repeat visual captures should use the current profile build or reinstall debug deliberately.
- **Git state.** `git status` shows pre-existing deletions in `Fresh REF/` and `newnavbar/`; untouched. A scratch Dart audit file `screenshots/audit-file.m` is untracked; left in place (should be removed or relocated before commit). `D:\APP\screenshots\library.db*` were pulled for read-only inspection and must not be committed.
- **Stale docs.** `README.md` (rejected UI), `PROJECT_STATE.md` (polished) and `docs/studli-previews/*` (different seed data) disagree; the running app + code were treated as ground truth.
