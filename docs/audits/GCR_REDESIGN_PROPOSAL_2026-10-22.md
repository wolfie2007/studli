# Proposed GCR replacement — approval draft

Historical proposal, subsequently approved by the owner. See [implemented rebuild and verification](GCR_REBUILD_DELIVERY_2026-10-22.md) for the current delivery status.

## Recommended direction

Make Google Classroom a clear way to bring study material into Studli, with a small, understandable connection to its original course and post. The student should always be able to answer: **Which account? Which courses? Where are my files? What is new? What needs me?**

Replace the current GCR screens and setup flow. Keep Studli's paper surfaces, typography and restrained tactile interactions. Keep the useful local-storage/download safeguards, and fix the faults in [the review](GCR_REVIEW_2026-10-22.md) before promising automatic saving.

An alternative is to patch the existing expanding cards. It is smaller initially, but keeps destination changes, first downloads, background preferences and error recovery mixed together. I recommend the replacement because those are different student decisions and should be made clearly.

This proposal is not an approved implementation or a pixel-verified design. No production behavior has changed.

## 1. One entry, one account, one complete setup

Keep Settings → Google Classroom. When connected, also provide a modest Classroom shortcut from the Library so daily use does not require hunting in Settings. Keep the existing main navigation destinations.

Opening from onboarding and Settings starts the same flow:

1. **Connect Google Classroom.** Say: “Save class files for offline study. Studli never uploads or submits your work.” Explain supported saving formats without claiming every Classroom item can be saved. School-account help is conditional.
2. **Choose courses.** Show account email at the top, search, clearly labelled course selection, teacher and section where available. Active courses first; archived courses in a separate optional section. No course is downloaded just because an account connected.
3. **Review what will be saved.** Each selected course gets a suggested new subject. A compact “Save to…” control optionally chooses an existing subject or edits the suggestion. Same-name sections get distinguishable suggestions; the student does not have to create containers before choosing courses.
4. **Save files.** Show counts and estimated download size before approval, including unknown-size exports and things that will stay as links. Example: “42 files can be saved. About 86 MB, plus 3 Google documents whose PDF size is not known yet. 5 other items can be opened in Google Classroom.” Offer “Save files” and “Back.” If the inventory changes materially before this first batch starts, show the changed review.

After the initial result, offer **“Automatically save new files”** as an explicit course policy. Explain: “Studli checks when Android allows, on unmetered networks. You can check manually any time.” The first review should not imply that all future files need another manual review if the student enables this policy. Manual saving should disclose/use the current connection policy consistently; recommend allowing an explicit manual save over the current network with size visible.

## 2. A calm Classroom home

Use dense, readable course rows. Essential state and destination are visible without expansion. Avoid a large administrative dashboard taking most of the first screen.

```text
Google Classroom                         Account
student@university.edu

Checked 8 minutes ago
3 new files saved · 2 items need you
[Check for new files]                 [Activity]

YOUR COURSES
Biology — Section A
Saves to Biology · Automatic saving on
18 saved · 1 new version                 >

Statistics — Section B
Saves to Statistics · Automatic saving paused
12 saved · Last checked yesterday        >

[Add courses]
Archived (4)                           >
No longer available (1)                 >
```

“Check for new files” discovers changes in chosen courses. “Add courses” refreshes the account inventory and opens selection. Pull-to-refresh means check for new files; it should not perform a third differently named operation. With no chosen courses, show “Choose courses to start” and an “Add courses” action, never “Up to date.”

The account page shows email, reconnect/switch/disconnect and the local-file retention rule. Reconnect leaves cached course rows visible. A small account notice gives the exact reason and next action.

## 3. Course details that answer actual questions

```text
Biology — Section A
Teacher name
Saves to Biology                     [Change]
[Open subject]               [Open Classroom]

Automatic saving                       On
Last checked today at 10:24

New versions (1)
  Week 4 lecture
  Your annotated copy is kept.
  [Save new version] [Keep this version]

Materials
  Week 5 lecture.pdf           Saved offline
  Reading list                Open in Google
  Lab sheet.docx              Cannot save here
  Week 6 slides               Couldn't save — Retry

More options: pause / files you removed / remove course
```

Group files by their Classroom post/topic where data is available; retain the post title, description and date, and a route to the original. Labels distinguish **Saved offline**, **Can be opened in Google**, **Couldn't save**, **New version**, and **Removed from Classroom — saved copy kept**.

The destination chooser changes only the destination. Pausing/resuming automatic saving keeps that choice. Changing destination explains the consequence: existing original files stay; Studli creates/reuses copies in the new subject. The review includes that extra storage. Do not quietly move annotated work or promise its bookmarks follow a newly created copy.

Archived courses can be browsed and explicitly saved by hand. Automatic checks apply only to selected active courses. When an active course becomes archived, retain its destination and local files, explain the change, and stop automatic checks for it.

If several courses save into one subject, the subject's Classroom control checks all linked active courses and says how many. It can open course management from there.

## 4. Activity with a way forward

Activity replaces “Sync details.” It shows the course, file, outcome and time. Filters: **Needs you**, **Saved**, **All**. New versions are distinct from failures.

| Situation | Student sees | Action |
|---|---|---|
| Temporary connection/service error | “Could not save this file. Your other files are safe.” | Retry this file / retry eligible failures |
| Missing school permission | “This account cannot download this file.” | Open source / reconnect only if authorization is the cause |
| Google PDF export too large | “Google could not export this as a PDF.” | Open in Google / ask for a PDF copy |
| Unsupported format | “Studli cannot save this format yet.” | Open in Google; retain item in inventory |
| Missing local file | “The saved file is missing from this device.” | Download again, unless deliberately excluded |
| Low storage | “Not enough space to save the remaining files.” | See needed space / retry after freeing space |
| Account needs consent | “Reconnect student@university.edu to continue.” | Reconnect; keep course inventory and local files visible |
| Teacher changed a file | “A new version is available.” | Save new version / keep current version |

Each active operation names its course and displays successful/failed/skipped/remaining counts, plus bytes when known. Large downloads show byte progress. “Stop downloads” stops network activity promptly; already saved files remain. Reopening the app shows durable outcomes rather than losing them with a controller.

## 5. Rules for files, versions and deletion

Proposed defaults:

- Save PDF and currently supported images. Export Google Docs/Slides correctly; add Sheets PDF export if verified output is useful. Inventory every attachment even when offline saving is unavailable.
- Keep links, YouTube and Forms as entries that open at their source. Do not invent offline versions of them. Office/ZIP files stay visible with an honest limitation; adding a converter is a separate future decision.
- Keep a student's saved original when a teacher edits/removes a source. New versions are separate files linked to the same source; no silent replacement or annotation migration.
- Deleting a local imported file means “Do not save this again” for that course. Explain this in the deletion confirmation/Undo flow. “Files you removed” allows restoring selected exclusions deliberately. Do not use “tombstones” in the interface.
- Opening a subject may clear its “new since your last visit” indicator. This should not be described as individual files having been read. Activity keeps a discoverable saved history.
- Removing a course or disconnecting keeps saved local materials. Account switching rebuilds account-specific course management without deleting study files. Show exactly which links/preferences will reset.
- Remote rename updates source information, while a student's custom local title remains theirs. A file reused across posts has one saved file with all source references.

The proposal remains a **read-only study-material feature**. Submission, grades, teacher workflows, automatic exam creation and a full Classroom replacement are excluded from this first rebuild. Preserving assignment descriptions/due dates as source context is useful; turning them into Studli tasks/exams needs a separate approved behavior.

## 6. Technical work required behind the screens

1. Correct native noninteractive worker authorization, export validation, peak-space accounting, cancellation/timeouts and structured errors. Prove real account/background behavior on Android.
2. Separate saved account state, course preferences, operation progress and material outcomes. Use one shared observable job coordinator, with durable results and account ownership. Keep per-course leases and cross-engine storage fencing.
3. Store courses, posts, attachment occurrences, local snapshots/versions and exclusions with explicit relationships. Migrate existing mappings/material links; do not wipe the library or demand a fresh start. Reuse matching files without duplicating post references, preserving every existing material identity and its bookmarks. Keep the current independent physical subject copies for this first rebuild; shared physical storage would need separately reviewed ownership/reference tracking, safe cleanup and backup tests.
4. Replace GCR setup/home/course/activity/account UI; correct subject/onboarding entry points. Use responsive actions, clear accessibility names/states and reduced-motion-aware animation.
5. Add focused regressions for the review findings, mock journeys, full analyzer/test gates, and emulator visual/interaction QA. Test live native auth separately from mocks. Do not call the feature complete based only on a green unit suite.

Historical rows do not contain every original post occurrence, and some legacy account ownership can be unknown. Preserve the known references, mappings and exclusions, mark missing context as unresolved, and enrich it only after a successful refresh bound to the confirmed account. Do not invent history or assign old links to whichever account signs in first.

## 7. Delivery order and acceptance

**First:** reliability fixes and migration contract, with tests against the old failures. No user files silently replaced or deleted.

**Second:** connect → choose courses → review → save, Classroom home, course detail, Activity and clear account recovery. All important loading/empty/offline/error states are designed with their recovery action.

**Third:** version saving and restored exclusions; broad account/course/format/failure checks; real background sign-in, process restart, disconnect/revocation; emulator light/dark, narrow/large text, TalkBack and motion verification.

Approval is for the direction and file policies above. It does not certify a finished implementation or approve an unreviewed future server/converter. The intended first rebuild is a reliable read-only Classroom material hub that fits Studli's existing library, with the current confusing GCR screens replaced.
