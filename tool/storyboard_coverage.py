"""Keep every storyboard frame traceable to its implementation destination."""
from pathlib import Path
import re

groups = [
    ("01", "ui/opening.dart", "First launch book outline, ribbon and wordmark; warm launches skip the reveal"),
    ("02 03 04 05 06 06b 07 07a 07b", "ui/onboarding.dart; native MainActivity.kt", "Onboarding, native selected-file access, optional notification consent and optional local setup"),
    ("08 25 62 63", "ui/subject_forms.dart", "Create/edit covers with live book preview; persisted reorder and accessible move actions"),
    ("09a 09b 09c 09d 18 33 65", "ui/library_shell.dart; ui/subject_book.dart", "Shelf, long names, full shelf, empty recovery, dark and larger-text variants"),
    ("10 10a 26 27 28 29 30 31 32 34 39 44 66", "ui/library_shell.dart; ui/material_row.dart; ui/reader_page.dart", "Subject navigation, file menus, searchable destinations, move/star/delete/Undo, selection, sort, filters and unavailable rows"),
    ("11 11a 11b 11c 17 21 41 42", "ui/import_page.dart; core/library_store.dart; native MainActivity.kt", "Review native selections, per-file metadata/destinations, duplicate decisions, verified local copies, size checks, live indexing and retry/open actions"),
    ("12 12a 19 45 46", "ui/search_page.dart; core/search_engine.dart; core/indexer.dart", "Offline content search, grouped passages, typo explanation, recents, scopes/date filters and indexing coverage"),
    ("13 13a 35 38 43 47 48 49 50 67 70", "ui/reader_page.dart; core/indexer.dart", "Real PDF/image readers, password retry, image zoom/text, page thumbnails, document matches/bookmarks, relink, tablet tools and persisted warm resume"),
    ("14 14a 14b 36 40 51 52 53", "ui/note_editor.dart; core/library_store.dart", "Rich notes, local drafts, save/discard, checklist/highlight, verified image attachments and attachment open/remove/export"),
    ("15 20", "ui/library_shell.dart", "Favorites grouped by subject, scoped search and empty browse recovery"),
    ("16 37 54 55 56 57 64 68 71", "ui/settings_page.dart", "Actual storage accounting, appearance/motion, optional reminder, cancellable reindex, About/privacy/licences/news and useful offline actions"),
    ("16b 16f", "ui/library_shell.dart; ui/subject_forms.dart", "Book action sheet, rename/add/open and explicit subject deletion scope"),
    ("16c 16d 16e 22 23 24 58 59 60", "ui/backup_pages.dart; core/backup_service.dart; native MainActivity.kt", "Streamed checksummed portable backup, native destination verification/receipt, archive inspection, merge/replace confirmation, staged cancellation, failure recovery and sharing"),
    ("61 69", "native MainActivity.kt; BackupReminder.kt; res/studli_mark.xml", "Native incoming share target, durable intake, optional local notification and original adaptive/monochrome launcher mark"),
]
mapping = {}
for identifiers, files, behavior in groups:
    for identifier in identifiers.split():
        assert identifier not in mapping, identifier
        mapping[identifier] = (files, behavior)
frames = re.findall(r"^screen-([\w]+)$", Path("docs/storyboard-frames.txt").read_text(encoding="utf-8-sig"), re.M)
assert len(frames) == 90, len(frames)
assert set(frames) == set(mapping), (set(frames) - set(mapping), set(mapping) - set(frames))
lines = ["# Studli storyboard implementation coverage", "", "All 90 frame texts/captions, the screen index and flow map were inspected before implementing the new design. Original SVG artwork and embedded fonts are used. This is implementation traceability, not a claim that 90 separate Android screenshots or every physical-device scenario were tested.", "", "Read `STUDLI_VERIFICATION.md` for the checks actually performed. The source HTML remains the visual authority; the old questionnaire/reference decisions are historical.", "", "| Frame | Implementation | Behavior/state |", "| --- | --- | --- |"]
for frame in frames:
    files, behavior = mapping[frame]
    lines.append(f"| {frame} | {files} | {behavior} |")
Path("docs/STUDLI_COVERAGE.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
