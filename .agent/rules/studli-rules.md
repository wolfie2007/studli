# Studli — Antigravity Agent Rules

1. Quality Benchmark: TOP 0.1% Mobile Craft (9.9/10). Reject sterile Material 3 dogma. Reference standards: Apple Fluid Interfaces, Cultured Code (Things 3), Linear Mobile, Panic Playdate.
2. Visual Verification Mandate: NEVER claim visual or UI tasks as done without capturing real screenshots on Android emulator (emulator-5554) and inspecting pixel-by-pixel for alignment, bounding box halos, and theme harmony.
3. Binary Capture Standard: In Windows PowerShell, never pipe stdout (> screenshot.png) as it corrupts PNG with UTF-16LE. Use: `adb shell screencap -p /sdcard/sc.png` and `adb pull /sdcard/sc.png <dest>`.
4. Workspace Hygiene: Never leave scratch SVGs, HTMLs, test MP4s, or build APK dumps in the repository. Always keep PROJECT_STATE.md updated as the single source of truth.
5. Quality Gates: Before completing, `flutter analyze` must have 0 issues and the full `flutter test` suite must pass.
