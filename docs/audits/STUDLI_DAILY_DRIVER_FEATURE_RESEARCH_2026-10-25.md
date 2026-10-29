# Pakistan research revision — current recommendation status

**Date:** 2026-10-25. **Audience clarified by owner:** all Pakistani universities/degrees, with computing and engineering as the likely primary audience. The owner rejected Class Kit and Study Desk. Those proposals below are historical rejected research, not an active roadmap. Flashcards, attendance/portal duplicates and generic planners remain excluded.

## What changed in the research method

Earlier revisions inferred product fit from foreign university guidance. This revision uses Pakistani institutional assignment/LMS artifacts, locally conducted research, and recent firsthand student discussions. Institutional documents establish specific rules, local research establishes bounded patterns, and Reddit posts provide qualitative examples only. None establishes national prevalence, Studli retention or willingness to pay.

## Local evidence and its limits

1. **Material sharing extends beyond an institutional LMS.** A 2026 qualitative case study at ABWA Medical College, Faisalabad describes Google Classroom alongside class/module WhatsApp groups and shared external resources. It involved 25 MBBS students at one private college; it cannot represent computing students or all Pakistan. [Study, published 12 October 2026](https://link.springer.com/article/10.1186/s44247-026-00306-4)
2. **Tech students visibly exchange course-specific resource collections.** An August 2026 FAST community post shares Programming Fundamentals notes, slides and past papers via Notion. September 2026 discussions request semester papers and point to senior/GitHub collections. These are self-selected public anecdotes, not a survey. [FAST resource collection](https://www.reddit.com/r/FASTNU/comments/1vuu21u/pf_notes_and_past_paper_here_you_go_up_vote_this/), [FAST sessional discussion](https://www.reddit.com/r/FASTNU/comments/1wi4850/sessionals_starting_from_coming_saturday/)
3. **Students use mixed sources to understand course content.** NUST/SEECS student discussions describe consulting slides, internet explanations and YouTube; responses disagree over how closely papers follow slides. This argues against a universal prediction engine or fixed study workflow. [NUST September 2026 discussion](https://www.reddit.com/r/NUST/comments/1wdgtgs/how_to_study_seecs/)
4. **Submission requirements vary.** NUST's LMS assignment-creation manual documents instructor-configurable file counts, types and size limits. It is an older manual with example settings, not proof of a present university-wide cap. [NUST manual](https://www.lms.nust.edu.pk/lms/assets/content/10.%20Assignment%20Creation%20in%20LMS%20Course.pdf)
5. **A universal handwritten-to-PDF assumption is wrong.** AIOU's Autumn 2025 Development Economics assignment requires typed Word/PDF submissions, rejects scanned handwriting generally, and separately allows Urdu/Arabic handwritten PDFs with a 5 MB cap. That rule belongs to the cited artifact, not all AIOU courses or Pakistani universities. [AIOU 2025 assignment](https://online.aiou.edu.pk/LIVE_SITE/TWO_O25/9315.pdf)
6. **Course packs are already part of some institutional provision.** LUMS describes faculty-developed course reading packages and reserves. A new resource repository alone is therefore insufficient differentiation and may duplicate existing access. [LUMS library collections](https://library.lums.edu.pk/library-collections)

## Candidate A: prepare a submission or print file

**Routine utility.** From existing library PDFs or selected photos, create the exact outgoing file: select/reorder pages, merge, rotate/crop, compress toward a user-specified limit, preview and share to the destination app. Preserve the original. Reuse a filename pattern when wanted, but never assume a universal institution format. Support typed PDFs as well as scans. Printing can use a deliberately selected page packet rather than sending a whole book/slide deck.

**Concrete example:** A student needs pages from a report plus an appendix in one file. They select those items, arrange them, choose a 5 MB limit if their assignment actually specifies it, inspect the result and export. The feature does not submit to a portal or claim submission success.

**What it replaces:** leaving the library, using a separate merge/compression site or scanner, then finding the result again. This is a plausible product inference from the artifact requirements, not an observed nationwide complaint.

**Verdict:** practical utility worth considering inside an existing file action sheet. It is commoditized and likely episodic. Do not promote it as a daily-retention breakthrough, promise lossless compression to any target, or default every assignment to scanned handwriting. It only earns development effort if students regularly perform these transformations on material already in Studli.

## Candidate B: find the relevant course explanation from a full problem

**Study candidate.** A student selects or photographs an authentic past-paper, assignment, lab or tutorial problem. Studli searches only the student's selected course material and shows the relevant pages, definitions and worked examples, each with a clear original source. The aim is to reduce the hunt through many files before the student can begin understanding the problem.

**Concrete example:** A student has a CPU scheduling numerical or a circuit-analysis problem. The result points to the related algorithm/method in uploaded slides and a worked example in the uploaded handout. For a theory course it can locate the discussion relevant to a long comparison question. It must say when no relevant source was found.

**Distinct from rejected proposals:** no student-authored short-question deck, no manual writing alongside PDFs, no class-preparation routine. It takes the actual work students already have as input.

**Distinct from existing Studli search:** OCR plus a keyword search box already exists. The proposed addition must handle a whole problem, recognize the relevant topic despite wording differences, and identify useful source pages. If it only searches extracted keywords or returns a generic answer, reject it. The harder cases include code, formulas, diagrams, poor scans and changes of notation. Capabilities must be evaluated on real course artifacts before any feasibility or quality claim.

**AI boundary:** direct source retrieval is the first product question. An optional explanation could be considered separately, with explicit network/data consent and cost/accuracy evaluation. Do not promise reliable auto-solving, guaranteed correctness, an exam prediction or AI-generated solved university papers.

**Verdict:** stronger study opportunity than the withdrawn features because it fits demonstrated resource-hunting behavior and Studli's existing library. Confidence in local workflow fit is medium; confidence in technical quality is unestablished. It may be especially useful near quizzes/assignments/exams rather than every single day.

## Additional ideas rejected before recommendation

- Rebranding Class Kit as a class folder or timetable card: owner already rejected that habit.
- Asking students to type and organize lecture notes on a phone as the central experience: not established locally and owner rejected the previous design.
- A public national notes/past-paper marketplace or a replacement class chat: cold start, curation/access rights, and substantial operational work; many collections already exist.
- A class inbox requiring students to manually forward every announcement: adds maintenance; existing imports already handle files. No claim that Studli can silently monitor private WhatsApp groups.
- Past-paper frequency charts presented as predictions: changing instructors, curricula and exams make the promise unreliable.
- A universal handwritten-assignment scanner: conflicts with explicit typed-work rules in at least one real artifact.
- Generic utilities outside the library (bill splitting, campus maps, canteen/transport feeds): no evidence here establishes sufficient advantage or reliable cross-campus data.

## Honest product conclusion

The research supports a document-preparation utility and a course-aware problem-to-source search as plausible candidates. It does not yet justify declaring either a universal daily driver. Broadening the audience to every university makes local variation more important, not less. The next useful evidence would be students showing their last actual file-preparation task and the last problem for which they hunted through course files. This is research scope, not a request to begin implementation.

No production code/UI changed. Prior successful analyzer/full-suite results belong to the earlier docs-only research work; no fresh runtime validation or new feature quality is claimed.

---

## Historical revision — rejected by owner
# Studli: university routine and study feature research

**Date:** 2026-10-25  
**Revision:** The owner rejected the earlier flashcard/retrieval-queue recommendation. It is withdrawn. Audience: university students. Exclude attendance, grades, fee status and other student-portal duplicates. Target daily university routines and substantial study work, without assuming an exam consists of short questions.

## Recommended pair

1. **Class Kit** for daily university use: connect a particular lecture/lab/tutorial to its actual working material, personal reminders, and session notes.
2. **Study Desk** for study: read an existing source while building substantial notes, explanations, worked solutions, or an assignment outline, with direct links back to source pages.

The combined product opportunity is the continuity between class and independent study. A student prepares the kit, captures what matters in class, then resumes that same material and unfinished work later. These are proposals supported by observed university workflows and adjacent products; they have not been validated with Studli users.

## 1. Daily routine: Class Kit

### Concrete example

Before a 10 am lab, the student opens the existing next-class entry. It has the experiment PDF they pinned, the page they last used, “Bring calculator,” and “Ask about the calibration step.” In the lab, a board photo and a brief note attach to that session and course. Later, the student resumes the same experiment and notes rather than hunting through subject folders and their camera roll.

### What the feature does

- Pin an existing PDF, image or note to the next or a selected class occurrence. Do not duplicate the actual file.
- Keep small personal “Bring” and “Ask” items against that class; optionally remind before it. They stay unresolved until the user completes or removes them. They are not attendance records.
- Open the pinned document at its last position directly from the class entry.
- Start a dated session note, or capture/import a board photo into the session and subject, with course/date already filled.
- Retain a chronological session history so missed explanations and notes can be found by the class where they arose.
- Use the existing timetable only as context; manually opening a kit must work without a configured schedule or notification permission.

### Why it could earn daily use

It gives the existing class strip a practical action: get ready, open what is needed, capture what changed, and continue afterward. The new value is personal working context attached to a real session, rather than showing institutional timetable information again.

The University of Melbourne recommends preparing with slides, adding details while listening, recording unclear points, and updating notes after the lecture. Its wider study guidance distinguishes application and analysis from rote learning. The feature translates those workflows into low-friction document access and capture; it does not claim that a class card improves grades. [Lecture listening and note-taking guidance](https://students.unimelb.edu.au/academic-skills/language-development/listening-and-speaking/listening-techniques), [University study guidance](https://students.unimelb.edu.au/academic-skills/study-skills/learning-strategies/study-more-effectively)

### MVP and rejection gate

First version: one linked material, one session note, board-photo capture, and personal class reminders. No location tracking, automatic recording, transcript generation, or automatic guesses about which file the lecturer will use.

**Reject this design if students must manually re-file everything each day or if opening a kit takes longer than opening the subject.** Pinning should be one action from the material menu; session creation should occur when a student actually adds something, not create endless empty folders. Class cancellation/rescheduling must preserve notes and personal reminders and let the student move them deliberately.

**Confidence:** medium. The workflow is well grounded; the phone-based habit and willingness to pin material remain unproven.

## 2. Study: Study Desk

### Concrete example

A student writes a lab discussion using a lecture slide and a textbook chapter. They capture the relevant graph/excerpt into their working note, write their own reasoning beneath it, and can jump back to each exact source page. Another student uses the same interaction to compare arguments across readings or document a multi-step calculation. The feature does not force work into a question/answer format.

### What the feature does

- Keep a document and an editable working note in one recoverable session.
- Add selected text, a page reference, or a cropped diagram to the note with a source link; let students write substantial explanations around it.
- Add more than one existing library source to the same working note without duplicating documents.
- Preserve each source position, note position, and current working context when the student leaves and returns.
- Use a reading/notes toggle or expandable sheet on a phone. Use a split view when screen width supports it. Never squeeze two unreadable panes onto a narrow portrait screen.
- Preserve existing source versions/identity so teacher file updates do not silently move an old note to an unrelated new page. A source link is not a complete academic citation; bibliographic export would be separate work.

### Why this is more than the current reader and notes

Studli already stores notes and opens PDFs. The gap is the working relationship between them: capture a passage/diagram, explain or use it, revisit its source, and resume the whole task. A separate note in the same subject does not provide that relationship.

LiquidText demonstrates that document excerpts, notes and links back to sources form a mature workflow in document-heavy work. This is evidence of an established product category, not evidence that copying it will produce differentiation. Studli's opportunity would be a compact offline workflow built around students' existing library and class materials. [LiquidText feature documentation](https://www.liquidtext.net/features)

Jisc's 2025/26 findings report that 39% of surveyed HE students lacked a suitable learning device at some point. Its 2024/25 report also found substantial connectivity barriers. These are UK survey results, not estimates for Studli's audience; they support treating phone usability and saved offline access as real design constraints. [Jisc 2025/26 summary](https://analytics.jiscinvolve.org/wp/2026/07/02/a-decade-of-digital-insights-reflecting-on-progress-and-looking-to-future-digital-experiences/), [Jisc 2024/25 findings](https://digitalinsights.jisc.ac.uk/reports-and-briefings/our-reports/2024-25-uk-higher-education-students-digital-experience-insights-survey-findings/)

### MVP and rejection gate

Start with one PDF and one note, source-page insertion, stable resume, and a usable keyboard layout. Add cropped diagrams and multiple sources after the basic phone journey is proven. Do not bundle an infinite canvas, full word processor, reference manager, or generative essay writer into this first feature.

**Reject a design where typing hides all useful source context or where selecting and linking an excerpt is slower than the student's existing copy/paste process.** Technical proof must cover scans and OCR, image-only pages, file replacement, deletion, backup/restore and keyboard behavior. No visual layout or engineering feasibility has been verified in this research session.

**Confidence:** medium-high for the workflow; medium for a successful narrow-phone implementation.

## 3. Conditional daily feature: personal coursework actions

Example: an assignment exists on the portal, but the student's actual next step is “Plot the experiment results,” using a saved data link and experiment PDF. The student has a 40-minute gap; Studli surfaces the step and its working materials. They can mark that it requires a laptop, so the app does not suggest it while they only have a phone.

This is worth exploring only as a lightweight extension of the two workspaces: one action title, linked working material, optional duration and equipment/device constraint. Keep official due dates separate from a personal plan to work on something. Detecting a timetable gap must leave room for meals, travel and rest; the app must not fill every gap or invent task durations.

Reading's university study guidance recommends working backward from assignment deadlines and setting weekly targets. The institutional deadline and the student's practical work plan are different pieces of information. [Reading: weekly and semester planning](https://libguides.reading.ac.uk/digital-study-skills/getting-organised)

**Decision:** hold behind Class Kit and Study Desk. Reject if it becomes a generic to-do list that students must maintain alongside another planner, or if the source link is its only advantage. Validate that students actually want to plan work inside Studli before adding a task system.

## 4. Conditional study feature: full-paper practice

Use an actual past paper or tutorial sheet, keep its solutions separate until the student chooses to compare, attach photographs of handwritten workings or a written response, and mark places to revisit. Resume an unfinished attempt. Support long solutions and essays rather than converting the paper into automatically generated short quizzes. A timer can be optional support, not the whole feature.

Washington University's Learning Center recommends using practice tests to identify areas needing work and identifying concepts behind problems. This supports a practice workflow, not automatic grading or predicted marks. [WashU study guidance](https://ctl.wustl.edu/learningcenter/resources/improve-your-processing-improve-your-studying/)

**Decision:** useful secondary candidate for exam preparation, but seasonal and dependent on available papers. It should not be sold as the first daily-use feature. Automatic grading of arbitrary university work is excluded.

## Ideas rejected in this revision

| Idea | Rejection reason |
|---|---|
| Attendance tracker, GPA calculator, fee or result dashboard | Explicitly rejected by the owner; duplicates portal administration. |
| Another timetable, exam countdown or decorative Today page | Studli already has timetable, exams and widgets; showing them together alone is insufficient new value. |
| Flashcards / short-question queue as the core | Owner rejected the fit; university work spans substantial problems, labs, essays and projects. |
| Standalone Pomodoro timer | Weak differentiation; another timer does not solve a course-workflow problem. |
| Automatic AI timetable that fills all free gaps | Unreliable duration and energy assumptions; creates rescheduling work and can consume rest time. |
| Generic AI chatbot or automatic lecture summary | Crowded, cost/trust and source-policy considerations; not needed for the proposed workflows. |
| New campus chat or group-project social platform | Would need classmates to switch tools; substantial collaboration/identity work before individual value. |
| Campus room availability, live transport, canteen queues | Potential routine utility but requires reliable institution/local live data not established here. Do not suggest a universal solution without such access. |
| Generic scanner or PDF merger as a headline | Could be a useful contextual utility, but is not enough by itself to establish a student daily habit. |
| Streaks, coins, leaderboards | Do not resolve the identified routine or study friction. |

## Build order and validation

1. Prototype Class Kit using the existing timetable entry and library materials. Test “prepare for next class -> capture a photo/note -> find it later.”
2. Prototype Study Desk on a real phone with a PDF, keyboard, source-page insertion and resume. Test a real lab/report/reading task, not a polished mockup with short dummy content.
3. Pilot with university students from several subjects. Observe their existing process first: how they reach slides, where they put board photos, how they work with notes and readings, and what happens when they resume work the next day.
4. Keep personal coursework actions and full-paper practice conditional on observed demand. Do not build all four at once.

Proposed product acceptance checks (targets, not measured results): a student can reach a prepared class material in one tap from its class entry; capture a class note/photo without choosing subject/date again; return to the exact document and note position; and complete a source-to-note-to-source journey without losing their place. In a small pilot, measure meaningful use across separate teaching days and whether the feature replaces an existing workaround. Do not count app opens or notifications as proof of utility.

## Evidence limits

This is desk research using official university guidance, a sector student survey, a relevant product's own documentation, and the existing repo inventory. It is not original field research. Most academic guidance is UK/Australian/US based; do not generalize prevalence or exact habits to the target campus. These sources establish plausible work patterns and design constraints. They do not establish Studli adoption, willingness to pay, engineering effort, improved grades or a guaranteed daily habit.

No Flutter source, app UI, dependencies or schemas were changed. The required `app-engineering` skill remains absent from the available installed catalog/filesystem, as recorded in the previous research session. Existing analyzer/test evidence from this same docs-only research work is 0 analyzer issues and 317/317 tests passed; those checks do not validate proposed features.


## Tools section proposal — owner direction, 2026-10-25

The owner proposed a Tools section containing roughly 5–10 useful utilities and confirmed campus-life as well as academic scope. This is a proposal to evaluate, not authorization to implement a fixed tool list. Earlier rejected feature ideas remain rejected.

Assessment: a compact tools surface is a reasonable product structure. Different students can use different utilities; no single tool must serve every student daily. However, a section label and a target tool count do not establish demand. Start with a few strong tools, measure real reuse, and expand when usage/feedback justifies it. Avoid promoting ten weak tiles as an upgrade.

Provisional shortlist for further assessment:

- **Split expenses:** food orders, rides, photocopying and project purchases; unequal shares and multiple payers; keep a small outstanding-dues ledger and share a clear summary through the existing messaging app. No participant installation required for the calculation/summary; manual settlement, no banking integration. Broad campus-life candidate, not yet validated.
- **Find a common free slot:** compare participating students' availability for a project meeting or activity. This adds group coordination rather than repeating a personal timetable. Participation/input friction is the major risk; reject a design requiring every classmate to install and configure Studli.
- **Copy text from a photo/PDF:** direct crop -> text -> copy/share. Distinct output from existing library search; existing on-device extraction may reduce engineering work, but supported scripts and recognition quality need actual validation. Do not promise reliable handwritten mathematics or Urdu based on the current Latin OCR description.
- **Quick references:** enter a DOI/URL or source details and format/copy a reference using verified bibliographic data. Potential academic utility, but more occasional and better suited after stronger tools; no AI-invented source metadata. LUMS explicitly provides citation-tool guidance: https://library.lums.edu.pk/citation-tools-library .

Keep a money-budget view within the money tool if validated; do not inflate tool count by listing closely related money features as unrelated tiles. Standalone generic calculators, QR scanners, timers, portal duplicates and previously rejected PDF preparation are not automatically revived by the Tools proposal.

Local supporting signal for money utility: a June 2025 NUST community expense discussion explicitly mentions sharing ride costs, while an August 2026 hostel guide discusses tracking personal expenses. These are firsthand anecdotes, not prevalence/price research; no reported prices are used in the recommendation. https://www.reddit.com/r/NUST/comments/1lecbx3 and https://www.reddit.com/r/NUST/comments/1vg0t3i .

Suggested selection gate: a tool solves a recognizable student job, is fast to open and finish, requires little setup, supplies value on a normal Android phone, and offers enough convenience over the student's current shortcut to be reused. Assess repeat use and completion in a pilot; do not use launch counts or questionnaire enthusiasm as proof.

No implementation, UI design, app tests or emulator verification performed for this product discussion.
