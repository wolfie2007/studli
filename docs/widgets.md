# Studli Android Home Screen Widgets — Technical Specification & Documentation

## 1. Preflight Answers

| Item | Repo Value |
|---|---|
| Application ID / Namespace | `app.studylibrary.study_library` |
| Native Widgets Package | `app.studylibrary.study_library.widgets` |
| Min SDK | `26` (Android 8.0 Oreo) |
| Compile SDK | Flutter compileSdkVersion |
| Target SDK | Flutter targetSdkVersion |
| Desugaring Needed? | No (`minSdk >= 26` provides native `java.time` APIs: `ZonedDateTime`, `LocalDate`, `ChronoUnit`) |
| MainActivity `launchMode` | `singleTop` |
| Deep Link Scheme | `studli://app/<route>` (`android:scheme="studli"`, `android:host="app"`) |
| Deep Link Delivery | Handled on cold start via `intent.data` and on warm start via `onNewIntent` |
| In-app Theme | `LibraryStore.theme` (`light`, `dark`, `system`). Widgets follow system day/night (`values` vs `values-night`) per locked decision D2 |
| In-app Language | Flutter pushes localized `labels` map in snapshot JSON per locked decision D3; native XML strings act as fallback |
| App Fonts | Satoshi (400, 500, 700), Cabinet Grotesk (500, 700, 800) |
| Widget Font | Satoshi (`@font/satoshi_medium`, `@font/satoshi_bold`) copied to `res/font/` |
| `home_widget` SharedPreferences file | `HomeWidgetPreferences` (excluded from cloud backup via `data_extraction_rules.xml`) |

---

## 2. Data Models Mapping

### Exams (Widget 1)
- Stored in SQLite table `exams` via `ExamRepository`:
  - `id` (UUID text)
  - `subjectId` (text nullable references subjects)
  - `subject` (text)
  - `date` (local `yyyy-MM-dd`)
  - `time` (local `HH:mm`, optional)
  - `room` (text, optional)
- UI: Tap opens `studli://app/exam/{id}`. Empty tap opens `studli://app/exam/new`.

### Classes / Timetable (Widget 2)
- Stored in `timetable_terms`, `timetable_classes`, `timetable_overrides`, `timetable_breaks`.
- Weekly repeating pattern (`weekday` 1 to 7, Monday = 1).
- Times in `HH:mm` format derived from `startMin` and `endMin`.
- UI: Tap opens `studli://app/timetable`, including the empty state.

### Continue Reading (Widget 3)
- Stored in `materials` table (`id`, `fileId`, `subjectId`, `title`, `page`, `total`, `opened`).
- Top 3 most recently opened items sorted by `opened DESC`.
- Book colors: `paper` (`white`), `ink` (`charcoal`), `orange`.
- UI: Tap opens `studli://app/file/{fileId}?page={page}`. Empty tap opens `studli://app/library`.

### Search & Quick Add (Widget 4)
- Fully static.
- Tap search pill: `studli://app/search`.
- Tap New note: `studli://app/note/new`.
- Tap Add files: `studli://app/import`.
- Tap Library: `studli://app/library`.

### Favorites Shelf (Widget 5)
- Subjects with favorited items or starred subjects.
- Top 3 items in user's order.
- UI: Tap book opens `studli://app/subject/{id}`. Empty tap opens `studli://app/library`.

---

## 3. Widget Catalog & Implementation

Every provider carries its own `android:label` and `android:description`, so the
Android picker names each widget instead of repeating the app name. Android 12+
previews use filled layouts (`widget_*_preview.xml`); Search reuses its static
filled layout. Earlier Android versions retain the app-icon fallback. In the app, the widget catalog
lives at Settings → Home screen widgets and is linked from the final onboarding
step.

### 1. Exam Countdown (`ExamCountdownProvider`)
- **Sizes**: 2x2 square and 4x2 wide (responsive breakpoint at width >= 250dp).
- **Layouts**: `widget_exam_2x2.xml`, `widget_exam_4x2.xml`, `widget_exam_empty.xml`, `widget_exam_loading.xml`.
- **Renderer**: `ExamCountdownRenderer.kt`.
- **Features**:
  - Urgent accent highlight when <= 3 days remaining.
  - "Today" accent banner when daysLeft == 0.
  - Dot timeline with custom left margins dynamically placed on API 31+.
  - Secondary exam list (up to 3 additional upcoming exams) in 4x2 layout.

### 2. Next Class (`NextClassProvider`)
- **Sizes**: 4x1 compact and 4x2 wide (responsive breakpoint at height >= 110dp).
- **Layouts**: `widget_class_4x1.xml`, `widget_class_4x2.xml`, `widget_class_empty_4x1.xml`, `widget_class_empty.xml`, `widget_class_loading.xml`.
- **Renderer**: `NextClassRenderer.kt`.
- **Features**:
  - State machine: `ClassState.Upcoming`, `ClassState.InProgress`, `ClassState.DoneForToday`, `ClassState.NoTimetable`.
  - Progress ring: Circular layer-list drawable filling during final 60 minutes before class and during lecture.
  - Done for today checkmark state with Next Day class preview.

### 3. Continue Reading (`ContinueReadingProvider`)
- **Sizes**: 4x1 and 4x2 responsive (breakpoint at height >= 110dp).
- **Layouts**: `widget_reading_4x1.xml`, `widget_reading_4x2.xml`, `widget_reading_empty.xml`, `widget_reading_loading.xml`.
- **Renderer**: `ContinueReadingRenderer.kt`.
- **Features**:
  - Physical book spine cards with paper white, charcoal, and warm terracotta orange finishes.
  - Hanging bookmark ribbon dynamically aligned to `(page / total)` progress on API 31+.
  - Displays primary and secondary recent reading materials.

### 4. Search & Quick Add (`SearchQuickAddProvider`)
- **Sizes**: 4x1 pill, 4x2 expanded with 3 bottom tiles, narrow 2x1/3x1 pill.
- **Layouts**: `widget_search_4x1.xml`, `widget_search_4x2.xml`, `widget_search_narrow.xml`, `widget_search_loading.xml`.
- **Renderer**: `SearchQuickAddRenderer.kt`.
- **Features**:
  - Floating pill surface matching Studli porcelain white paper background.
  - Instant one-tap deep links to Search, Note Editor, File Import, and Library.

### 5. Favorites Shelf (`FavoritesShelfProvider`)
- **Sizes**: 4x1 compact shelf and 4x2 desk shelf (responsive breakpoint at height >= 110dp).
- **Layouts**: `widget_favorites_4x1.xml`, `widget_favorites_4x2.xml`, `widget_favorites_empty_4x1.xml`, `widget_favorites_empty.xml`, `widget_favorites_loading.xml`.
- **Renderer**: `FavoritesShelfRenderer.kt`.
- **Features**:
  - Tactile physical stack of 3 books with alternating spines and item counts.
  - Analog tea mug illustration on the shelf surface.
  - Deep link directly into favorited subject or document collection.

---

## 4. Native Architecture & Battery Healing

- **Zero Flutter Engine in Background:** Widgets are built 100% using Android `RemoteViews` XML and Kotlin `AppWidgetProvider`. No Flutter engine is ever spawned by widget providers.
- **Pure JVM Logic:** `WidgetLogic.kt` computes all dates, days left, class states, ring percentages, and bookmarks with zero Android framework dependencies (100% JVM unit testable).
- **Single Boundary Alarm:** `BoundaryScheduler` arms at most one inexact alarm (`AlarmManager.setAndAllowWhileIdle`, RTC type) for the next transition (next midnight + 5s, class window 5-min step, or class end).
- **Self-Healing Design:** Render-time clock calculations ensure days left and classes are always recalculated when inflated or updated, preventing stale states even if OEM aggressive battery management delays a background alarm.
- **Safe Deep Linking:** All `PendingIntent`s use `FLAG_IMMUTABLE or FLAG_UPDATE_CURRENT` with unique data URIs, routing cleanly into `MainActivity` with `singleTop` launch mode.
- **Visible tab destinations:** Valid Library/Search/Favorites/Settings links dismiss ordinary screens covering the shell through `Navigator.maybePop` before selecting the tab. A protected screen keeps its existing save/confirmation/busy handling; if it remains active, the request stops without changing the tab underneath or replaying later. Retry the widget after resolving that screen. Detail links retain their existing behavior.

---

## 5. Verification & Test Matrix

- **Kotlin tests**: 15 passing, zero failures/errors (`:app:testDebugUnitTest`; 12 logic and 3 contract tests).
- **Flutter coverage**: snapshot/route checks, picker resource contracts, compact ring minimum-height budget, Settings and onboarding navigation/back, and a 320dp/2× text catalog journey. Final full-suite results are recorded in `PROJECT_STATE.md`.
- **Static analysis**: zero issues (`flutter analyze`).
- **Device evidence**: `screenshots/widget-review-*.png` on `emulator-5554`; screen/state inventory and verification limits are recorded in `PROJECT_STATE.md`.
- **APK overhead**: not measured in this session.
