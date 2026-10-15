# Studli — Universal AI Agent Guidelines & Engineering Rules

> **Applies to:** Google Antigravity, Gemini CLI, OpenAI ChatGPT / Codex, Anthropic Claude, Cursor, and any automated AI coding assistant working on `D:\APP`.

---

## 1. Quality Benchmark: TOP 0.1% Mobile Craft (9.9/10)

Studli is NOT a generic Flutter prototype. We reject sterile corporate Google Material 3 dogma. All interactions and visual surfaces must adhere to the highest standard of mobile interaction design:
- **Apple Fluid Interfaces (Chan Karunamuni, Marcos Alonso, Nathan de Vries):** Real-time gesture tracking, interruptible natural springs, zero input latency.
- **Cultured Code (Things 3):** Tactile squircle ink checkboxes, micro-spring scale bounces on toggle, crisp typography, and quiet elegance.
- **Linear Mobile (Karri Saarinen, Tuomas Artman):** High-density craft, instant response times, pristine surfaces, perfectly balanced contrast.
- **Panic (Playdate / Analog Delight):** Physical analog delight, organic hand-drawn details, tactile feedback.

---

## 2. Visual Verification Mandate (Strictly Enforced)

1. **NO BLIND PASSES:** Never declare visual or UI work "complete" without verifying the change on the running Android Emulator (`emulator-5554`).
2. **BINARY CAPTURE ONLY:** On Windows PowerShell, **NEVER** pipe stdout (e.g., `adb exec-out screencap -p > screenshot.png`) as PowerShell encodes standard output to UTF-16LE, corrupting the image. Always use:
   ```powershell
   adb -s emulator-5554 shell screencap -p /sdcard/sc.png
   adb -s emulator-5554 pull /sdcard/sc.png "D:\APP\screenshots\<screen_name>.png"
   ```
3. **PIXEL-BY-PIXEL INSPECTION:** Inspect every captured screenshot with image viewing tools to verify:
   - Zero bounding box shadows or muddy color halos around illustrations/books.
   - Perfect margins: no text or item counts squished against border brackets.
   - Frosted porcelain white navigation pill matching the `#fffefc` paper background.
   - Zero clipping or solitary collapsing buttons during scrolling.

---

## 3. Single Source of Truth & Repository Hygiene

1. **Update `PROJECT_STATE.md`:** After completing work in any session, you **MUST** update `D:\APP\PROJECT_STATE.md` with:
   - Summary of changes and root cause explanations.
   - Updated screen inventory and test results.
2. **NO TRASH FILES:** Never dump temporary scripts, `.mp4` recordings, `.diff` dumps, scratch SVGs, or old build APKs in the repository root or docs folders.
3. **NEVER DELETE USER REFERENCES:** Keep `D:\APP\Fresh REF` intact at all times; it contains reference assets provided by the project owner.

---

## 4. Explicit Deferred Items (DO NOT TOUCH)

The project owner has explicitly deferred three components until design references are provided:
1. **Screen 4:** Empty state illustration redraw (`assets/studli/screen-04-1.svg`).
2. **Screen 15:** Tea cup visual & click reaction animation (`assets/studli/icon-tea.svg`).
3. **Screen 21:** Backup wax seal stamp redraw (`assets/studli/screen-21-stamp.svg`).

> **MANDATE:** Do **NOT** modify or attempt to redraw these three items until the user explicitly provides reference artwork and requests the change.

---

## 5. Verification & Health Check Gates

Before concluding any session or turn, you must run and verify:

```powershell
# 1. Static Analysis (Must be 0 issues)
$env:JAVA_HOME = "D:\SDK\java\jdk-17.0.20.1+1"
$env:Path = "D:\SDK\flutter\bin;D:\SDK\java\jdk-17.0.20.1+1\bin;D:\SDK\android\platform-tools;$env:Path"
flutter analyze

# 2. Automated Test Suite (Must pass all 23 tests)
flutter test
```

<!-- app-engineering-auto-load -->
## App Engineering Skill
For every Flutter, Dart, or mobile-app task involving implementation, debugging, refactoring, code review, testing, or visual QA:
- Load and follow the app-engineering skill BEFORE investigating or editing code.
- Clarify important ambiguities before implementing user-facing behavior.
- Trace relevant code and potential regressions before changing anything.
- Verify actual results. Never claim tests, builds, or visual checks passed without evidence.
For unrelated tasks, do not load this skill.
