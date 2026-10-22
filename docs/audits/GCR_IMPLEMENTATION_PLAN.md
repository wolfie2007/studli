# GCR rebuild contract — approved 22 October 2026

Owner approved the replacement proposal, backend fixes and preservation policies. This refines that approval after an independent student-perspective review. Baseline screenshot capture remains skipped; finished UI still requires emulator verification.

## Observable behavior

- Connect shows the bound account; onboarding and Settings lead into the same course-selection flow.
- Selected course, destination, automatic saving and batch approval are distinct. Manual checks discover; manual-only courses require Review → Save. Existing mapped files, IDs, bookmarks and exclusions survive migration.
- Selection shows teacher/section and search. Review shows actual files, destination, sizes/unknown exports and unavailable/source-only entries. One bottom primary action, responsive stacked secondary actions, safe-area padding.
- Home exposes each chosen course's destination, checked time and useful counts. Archived/inaccessible courses remain discoverable. Account recovery retains cached inventory.
- Course opens saved files, source posts/links, new-file review, versions and exclusions. Automatic saving is a separate preference. A subject linked to several courses checks every active linked course.
- Source post/context and all attachment occurrences are durable. Repeated occurrences share one course-file identity. Full successful enumeration is required before source removal is recorded.
- Changed source files never overwrite local study work. Save new version preserves old material IDs; Keep current acknowledges that remote revision only. Excluded files are restored explicitly.
- Remove/re-add retains course exclusions; disconnect explains its account-memory reset. No destructive migration or shared physical blob conversion.
- Worker authorization is account-bound and never invokes authentication UI. Unknown legacy ownership requires explicit reconnect. Downloads have abort/timeout, peak-space checks and separate binary/export validation. Local, account and remote errors keep appropriate recovery.

## Implementation boundaries

Schema v9 adds automatic-saving preference and separate source occurrence/version metadata. Existing tables and material identities stay intact. Generation merge clones new local tables; portable backups remain credential-free. Account identity/email stay local. Version/import mutations retain account/lease fences.

Use the installed Google sign-in platform interface's explicit account authorization request (no interactive authentication in workers); make its existing dependency direct without upgrading its version. Verify this boundary with mocked platform calls and real Android native build. Real university consent/background success needs an available account; never imply a fake proves it.

Replace GCR screens with home, choose/review, course, Activity and account flows. Reuse app design tokens/reader routes. One page-owned controller shared by child screens, store/resume refresh for external commits, durable inventory/results. No production mock switches.

## Proof

Run meaningful red/green regressions for export size, low space/result delivery, missing-local repair, previews, mapping/pause, source inventory, versions/exclusions and noninteractive auth. Add widget journeys and narrow/large-text checks. Run full analyze/tests, native build/tests, independent implementation review. Inspect finished light/dark and important empty/error/recovery states on emulator-5554 using isolated fixture storage/package or a disposable deployment environment; do not reset the normal library. Record screenshots and actual results in PROJECT_STATE.md and a delivery report.
