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

### Exams
- Stored in SQLite table `exams` via `ExamRepository`:
  - `id` (UUID text)
  - `subjectId` (text nullable references subjects)
  - `subject` (text)
  - `date` (local `yyyy-MM-dd`)
  - `time` (local `HH:mm`, optional)
  - `room` (text, optional)
- UI: Tap opens `studli://app/exam/{id}`. Empty tap opens `studli://app/exam/new` (opens Add Exam bottom sheet).

### Classes / Timetable
- Stored in `timetable_terms`, `timetable_classes`, `timetable_overrides`, `timetable_breaks`.
- Weekly repeating pattern (`weekday` 1 to 7, Monday = 1).
- Times in `HH:mm` format derived from `startMin` and `endMin`.
- UI: Tap opens `studli://app/subject/{subjectId}`. Empty tap opens `studli://app/timetable/import`.

### Continue Reading
- Stored in `materials` table (`id`, `fileId`, `subjectId`, `title`, `page`, `total`, `opened`).
- Top 3 most recently opened items sorted by `opened DESC`.
- Book colors: `paper` (`white`), `ink` (`charcoal`), `orange`.
- UI: Tap opens `studli://app/file/{fileId}?page={page}`.

### Favorites Shelf
- Subjects with favorited items or starred subjects.
- Top 4 items in user's order.
- UI: Tap book opens `studli://app/subject/{id}`. Empty tap opens `studli://app/library`.

### Search & Quick Add
- Fully static.
- Tap search pill: `studli://app/search?focus=1`.
- Tap New note: `studli://app/note/new`.
- Tap Add files: `studli://app/import`.
- Tap Library: `studli://app/library`.

---

## 3. Native Architecture

- **No Flutter Engine:** Widgets are built entirely using Android `RemoteViews` XML and Kotlin `AppWidgetProvider`.
- **Pure Logic:** `WidgetLogic.kt` computes all dates, days left, class states, ring percentages, and bookmarks with zero Android framework dependencies (100% JVM unit testable).
- **Single Boundary Alarm:** `BoundaryScheduler` arms at most one inexact alarm (`AlarmManager.setAndAllowWhileIdle`, RTC type) for the next transition (next midnight + 5s, class window 5-min step, or class end).
- **OEM Battery Healing:** Self-healing render-time clock calculations ensure days left and classes are always recalculated when inflated or updated.
