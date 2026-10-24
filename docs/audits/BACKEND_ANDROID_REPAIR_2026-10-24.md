# Backend and Android repair — 2026-10-24

Status: implementation and verification in progress.

Scope: repair BA01–BA15 from [the review](BACKEND_ANDROID_REVIEW_2026-10-24.md), preserve existing local content and owner changes, and avoid unrelated redesigns. Native engine registration and permission/channel behavior, durable storage ownership, sync progress and lifecycle cancellation are the regression boundaries.

Plan:

1. Register context-safe Android operations with every Flutter engine; keep dialogs/pickers Activity-bound. Verify a real WorkManager engine.
2. Persist snooze and backup deadlines; expire/reword delayed alerts; inspect channel-level permission; pin queued incoming shares. Exercise native policies and emulator delivery.
3. Bound search/extraction work and cancel inactive work; move crypto off the UI isolate; reclaim only storage with no live ownership; test cancellation and reader/restore safety.
4. Reject permanent oversized files, request topic scope with reconnection, and checkpoint/budget background sync. Verify mocked transport failure and resume boundaries.
5. Run analyzer, full Flutter/native tests, debug build, independent review and disposable-AVD runtime checks. Install the final normal APK with data-preserving adb replacement on emulator-5554 and inspect relevant captures.

Physical-device/OEM battery behavior, real Google authorization/managed-account policy and production delivery require their respective environments; these are verification limits, not reasons to omit the code repairs.
