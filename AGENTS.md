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

## 2. Copy Discipline: Signal Only (Strictly Enforced)

**Operating rule:** Cut taglines, helper text and secondary labels. If a screen needs them to make sense, fix the layout.

Studli is a tool, not a brochure. Every visible word competes with the user's content. Text is a last resort, not a design fix. Treat this as a release gate, equal to `flutter analyze` and `flutter test`.

**Definitions**
- **Tagline** — a voice or marketing line that sells the screen ("Keep a spare copy.", "A little closer to class."). Remove it unless a one-time first-run moment genuinely cannot work without it.
- **Helper text** — a sentence under a control explaining what the control already says. Remove it; use a clearer label, visible state, or inline validation instead.
- **Secondary label** — a subtitle that restates or decorates the primary label ("Your week." + "My Schedule"; "Offline library" + "Still right here"; "(optional)" after a field). Remove it.

**Default to deletion.** Before adding supporting copy, ask:
1. Does the primary action, label, icon, or state already communicate this?
2. Can grouping, order, spacing, a divider, trailing value, chip, icon, preview, or progressive disclosure replace the words?
3. Would a first-time user still complete the task with the text removed?

If yes to any, remove the text. Never compensate for a weak layout with an explanatory paragraph.

**Layout-first replacements**
- **Settings/list rows:** one label plus the current value on the trailing edge. Move explanations to an optional info sheet, not under every row.
- **Long explanations:** convert to 3–5 short bullet rows or a dedicated About/Privacy page. Never ship a wall of text.
- **Forms:** keep persistent labels; reserve placeholders for examples only; mark required fields instead of appending "(optional)" to most fields; hide optional fields behind "More details".
- **Empty states:** one short line describing what belongs here plus one primary action. No pep talk, no brand tagline.
- **Onboarding:** at most three screens, one idea each, a visible Skip, ending on a real action. Prefer contextual tips over a carousel (Apple HIG).
- **Status:** use a chip, icon, or trailing value. Do not repeat "Available offline" or "Kept offline" on every row.
- **Errors and trust:** state cause plus next action in one sentence. No blame, no filler.

**The only text allowed to stay**
Keep copy that prevents a mistake, data loss, security/privacy harm, failed recovery, or an accessibility failure: destructive confirmations, encryption/backup consequences, permission rationale, validation and recovery errors, legal/compliance text, and changing status the user must know. Tighten every survivor to one short sentence or one label. Never remove semantics labels, hint/error text required by screen readers, or platform-mandated disclosures.

**Copy budget (hard review checks)**
- Page title: at most 6 words. Row label: at most 4. Button: verb + object.
- At most one short supporting line per section; zero full-sentence subtitles on list rows.
- No "(optional)" suffixes on more than one field per form; no "e.g." placeholder prose.
- A screen that exceeds the budget has a layout problem. Redesign it; do not add more copy.

**Research before writing**
When the right cut is unclear, search current guidance instead of guessing. Prefer official sources:
- Apple Human Interface Guidelines — [Writing](https://developer.apple.com/design/human-interface-guidelines/writing) and [Onboarding](https://developer.apple.com/design/human-interface-guidelines/onboarding)
- [Material Design 3 content design and punctuation](https://m3.material.io/foundations/content-design/style-guide/grammar-and-punctuation)
- NN/g — [Aesthetic and Minimalist Design](https://www.nngroup.com/articles/aesthetic-minimalist-design/), [Progressive Disclosure](https://www.nngroup.com/articles/progressive-disclosure), and [reducing cognitive load in forms](https://www.nngroup.com/articles/4-principles-reduce-cognitive-load/)
- [GOV.UK writing for user interfaces](https://www.gov.uk/service-manual/design/writing-for-user-interfaces) — "Fix the interface so it does not need explaining."

Cite links for material findings in the final report. Research exists to decide what to remove or restructure, never to justify extra copy.

**Verification**
For any UI change: capture the screen before and after on `emulator-5554`, inspect the pixels at normal and 1.3–2.0 text scale and at 320 dp width, and confirm removed copy left no clipped layout, orphaned control, or ambiguous action. Report the number of visible strings removed and list any survivor with its safety reason. If copy was cut because the layout changed, re-test the full journey, not just the screenshot.

---

## 3. Visual Verification Mandate (Strictly Enforced)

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

## 4. Single Source of Truth & Repository Hygiene

1. **Update `PROJECT_STATE.md`:** After completing work in any session, you **MUST** update `D:\APP\PROJECT_STATE.md` with:
   - Summary of changes and root cause explanations.
   - Updated screen inventory and test results.
2. **NO TRASH FILES:** Never dump temporary scripts, `.mp4` recordings, `.diff` dumps, scratch SVGs, or old build APKs in the repository root or docs folders.
3. **NEVER DELETE USER REFERENCES:** Keep `D:\APP\Fresh REF` intact at all times; it contains reference assets provided by the project owner.

---

## 5. Verification & Health Check Gates

Before concluding any session or turn, you must run and verify:

```powershell
# 1. Static Analysis (Must be 0 issues)
$env:JAVA_HOME = "D:\SDK\java\jdk-17.0.20.1+1"
$env:Path = "D:\SDK\flutter\bin;D:\SDK\java\jdk-17.0.20.1+1\bin;D:\SDK\android\platform-tools;$env:Path"
flutter analyze

# 2. Automated Test Suite (full suite must pass)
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
