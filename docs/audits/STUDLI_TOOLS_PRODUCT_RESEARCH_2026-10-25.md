# Studli Tools: product research beyond discussions

**Date:** 2026-10-25. **Audience:** Pakistani university students generally; likely emphasis on tech degrees. **Current owner decisions (corrected):** three tools are locked: Bill Roulette, Scan to PDF and the offline one-phone Imposter game. The owner explicitly dropped Listen to Readings; it is excluded from the active scope and budget. Transfer and other rejected tools are excluded. Historical candidate evaluations below describe earlier research; approval of tools does not by itself establish their final detailed implementation.

## Research basis

Reviewed first-party product documentation, official Google Play listings and open-source project repositories. This is broader than the earlier student-discussion searches. Store download bands establish worldwide cumulative distribution, not active usage, student usage, Pakistan adoption or success inside Studli. Vendor claims about campus reach are not independently verified here. No student interviews or app usability trials were conducted.

## 1. Keep: bill roulette / finger chooser, with optional bill split

A finger chooser selects one person; a bill divider calculates each person's share. They should be explicit modes of one tool rather than several tiles. Finger selection can avoid typing a list of names: participants touch the screen, a short visible draw chooses one. A conventional name spinner remains useful when fingers do not fit. The participant limit depends on actual multitouch support and must never be promised universally.

The official Chwazi listing describes choosing who pays, selecting a first player and making teams, works offline, and shows a Google Play 1M+ download band. This is a mature product precedent for the owner's liked interaction, not an original concept or proof of Pakistani student demand. https://play.google.com/store/apps/details?id=com.tendadigital.chwaziApp

No payment is collected or initiated by a draw. Keep team selection and presentation order inside this same chooser if ever added; they do not justify separate tools.

## 2. Strongest new practical candidate: phone-to-laptop handoff

Student job: move a PDF, board-photo batch, document, link or short text between a phone and a laptop without emailing it to oneself or hunting through a messaging conversation. Existing saved Studli material provides a natural starting point.

Preferred proposed experience: open a receiver page on the laptop, pair with a QR/code, and send. The receiver should not need a Studli account or a desktop installation for a one-off handoff. This receiver experience is a design target, not a currently implemented capability.

Evidence: LocalSend's official listing shows a 10M+ Google Play download band and documents cross-platform local-network file transfer. PairDrop demonstrates browser-based file/text exchange, device pairing and temporary rooms. https://play.google.com/store/apps/details?hl=en&id=org.localsend.localsend_app ; https://github.com/localsend/localsend ; https://github.com/schlagmichdoch/PairDrop ; https://pairdrop.net/

Main gate: reliable pairing on real campus/hostel networks, laptop browsers and personal hotspots. Network isolation and firewall behavior can defeat a local transfer design; browser signaling/relays are different from fully offline local transfer. Do not advertise offline, no-cloud or universal network compatibility until the chosen implementation proves those properties. This is a larger engineering item than a spinner, and strong alternatives already exist. It earns a place only if direct library handoff and low setup provide enough convenience.

## 3. Strongest new academic candidate: listen to saved readings

Student job: select a saved reading, chapter or page range and listen while travelling or away from the screen, then resume later. A normal audio-player experience needs pause/resume, speed, a sleep timer and reliable saved position. This proposes reading the actual text, not generating a summary or synthetic discussion.

Evidence: @Voice's official Google Play listing shows 10M+ downloads and documents reading PDFs, documents and text aloud. Speechify's official listing also shows 10M+, supporting an established listening category rather than an untested hypothetical feature. https://play.google.com/store/apps/details?id=com.hyperionics.avar ; https://play.google.com/store/apps/dev?hl=en-US&id=5684051448916365523

Studli advantage to investigate: the material is already saved, so the student does not re-upload or export it into another reader. The feature can be accessible from Tools and from a material's action menu.

Main gate: reading order and OCR quality. Formula-heavy notes, code, tables, diagrams and fragmented slides may make poor audio. Test ordinary readings first; do not promise reliable spoken mathematics, all scripts, all voices, offline speech availability or learning gains. This is broader academically than a short-question system but will not fit every course.

## 4. Social candidate: one-phone pass-and-play

Example: a short imposter/word game for friends in a campus break. Pass one phone to show each person's hidden word; one player has a different role; the group talks and votes. Only the host needs Studli; it works without a network when the content is local.

Evidence: the official Find the Imposter and Word Wolf listings each show 1M+ Google Play download bands and describe offline play with a single shared phone. https://play.google.com/pc-store/games/details?hl=en-IE&id=at.vucak.impostor ; https://play.google.com/store/apps/details?hl=en_SG&id=com.QdanApp.WordWolf

This is openly a social game, not a study aid. It may suit the social appeal signalled by the owner's interest in bill roulette, but that fit is an inference and not approval. A Pakistani/Roman Urdu word pack would be a proposed original content task, not an existing Studli capability or licensed copy of a competitor's content. One compact game is a candidate; an arcade library is not implied.

## Ideas screened out

- **Carpool network:** local products Humrahi and Fast Wheels show that the category exists, but verification, matching, communication, safety and network density make it a standalone service rather than a small Tools tile. Vendor campus/adoption claims were not verified. https://www.humrahi.app/ ; https://fastwheels.app/university-carpool
- **Student marketplace/lost-and-found feed:** needs listings, local participation, abuse handling and ongoing operations; not an instant solo utility. Reevall's first-party site is an example of a campus marketplace product, not evidence that Studli should launch one. https://reevall.com/
- **Presentation remote:** a real category exists, but the examined Remote for Slides listing needs a Chrome extension and supports Google Slides. That fails a promise of simply controlling arbitrary PowerPoint on a university classroom PC. https://play.google.com/store/apps/details?id=xyz.limhenry.slides.lite
- **Generic/scientific calculator:** RealCalc demonstrates large worldwide distribution, but that does not establish an advantage for Studli over existing calculators. Do not add it merely to fill a slot. https://play.google.com/store/apps/details?hl=en&id=uk.co.nickfines.RealCalc
- **Generic polls, common availability, citation formatter, copy-text tile and personal budget system:** remain rejected by the owner; product research does not quietly revive them.
- **Code visualizer/auto-solver:** requires a credible execution or mathematical engine and substantial correctness/security work; do not disguise a new complex product as a small utility.

## Current selection

Only the bill/chooser concept has positive owner feedback. Recommend evaluating phone-to-laptop handoff and document listening as the two substantive new candidates. The one-phone game is a distinct social option. Keep the list at four concepts rather than filling a quota of ten. Prototype the relevant interaction and test with the intended students before claiming Studli retention or a daily habit.

Research and documentation only. No app implementation, emulator work, test execution or feature feasibility proof occurred in this revision.

## Scan to PDF feasibility — owner proposal, 2026-10-25

The owner proposed automatic document capture/edge crop, PDF creation and share/save without watermarks, and asked feasibility and app-size impact. This is a feasibility inquiry, not an instruction to implement. Positive feedback clearly includes bill roulette. The numbered feedback is read as accepting document listening and rejecting transfer, but the previous answer's mixed numbering means the party-game status should not be treated as approved.

### Recommended lightweight route

Integrate Google's Android ML Kit Document Scanner (`play-services-mlkit-document-scanner:16.0.0`) through the existing native bridge. It supplies automatic capture/document detection, edge cropping, rotation/perspective correction and a review/edit flow; PDF and JPEG outputs are supported. Google also documents filters and optional ML cleaning in its full mode. Studli can then expose Save PDF, Share PDF and, if desired, Save to subject. Manual crop adjustment remains necessary when detection is wrong; do not promise perfect automatic edges on every background or curved book.

Official capabilities: https://developers.google.com/ml-kit/vision/doc-scanner . Android integration and size: https://developers.google.com/ml-kit/vision/doc-scanner/android .

### Size and device-storage answer

- Google publishes **approximately 300 KB of additional app download size** for the scanner SDK. This is a vendor estimate, not a measured APK delta for Studli. Small native bridge/UI code and dependency sharing/shrinking affect the final result; no arbitrary total range is presented as measured.
- The scanning models, logic and scanner UI are separately delivered through Google Play services, rather than bundled in Studli. The initial feature use may need a network download and a wait. Google does not specify a fixed scanner-module download size in the consulted documentation; do not invent one.
- These components occupy device storage under Play services. Small Studli download impact is not zero total device-storage overhead. Saved scans additionally consume storage according to page count/image resolution.
- Exact Studli impact requires matched release builds with/without the integration, same Flutter/toolchain/settings/ABI, comparing APK/AAB delivery sizes. A debug universal APK is not a release-download estimate. No such comparison was run in this inquiry.

Storage/install behavior: https://developers.google.com/ml-kit/tips/installation-paths .

### Cost, watermarks and compatibility

ML Kit's on-device APIs are offered at no cost: https://developers.google.com/ml-kit/guides . There is no reason for Studli to impose a scan subscription or watermark. Watermark-free output is a product requirement we control, not a claimed observation from an untested SDK run. If controlling PDF composition is necessary, Android's built-in PdfDocument can generate the final file from the SDK's processed JPEG pages without adding another PDF-generation dependency: https://developer.android.com/reference/android/graphics/pdf/PdfDocument .

Google's scanner supplies its own capture/edit screens; customization is limited to documented configuration. A completely bespoke Studli camera UI would require a different approach. It runs document processing on-device and uses Play services' camera permission. It requires Android API 21+ and at least 1.7 GB total device RAM. Studli currently declares minSdk 26, satisfying the OS minimum. Play services availability, initial module acquisition and unsupported-device recovery must be handled. Offline scanning is available once required components are present; do not promise first-use offline operation.

### Existing app fit and integration risks

Inspected pubspec.yaml, Android app Gradle, PlatformBridge and relevant MainActivity branches after loading the project's app-engineering skill. Existing PDF reading/import, FileProvider sharing and native bridge can be reused; the scanner SDK is not currently declared. Current ML Kit text recognition is OCR, not this scanner pipeline. No need to bundle OpenCV solely for this recommended route.

The existing generic native `save` branch uses application/zip for every non-image file. Scanner export must extend/introduce an explicit PDF MIME path; blindly reusing it would produce the wrong save-document type. SDK content URIs must be copied into an owned temporary/durable file before reuse by existing internal-file sharing and importer code, with cancellation/lifecycle/free-space/cleanup handled. No implementation, schema change, scanner quality check, watermark inspection or release-size measurement occurred here.

**Skill discovery correction:** the app-engineering skill is present at `.opencode/skills/app-engineering/SKILL.md` and was loaded in this turn. Previous claims that it was absent resulted from an incomplete search outside that project location; historical notes are superseded by this correction.

Feasibility-session health checks: `flutter analyze` observed exit 0 / no issues in 18.5s; `flutter test` observed exit 0 / all 317 passed in 1:52. No scanner code, dependencies, manifests or UI were changed, so these results do not prove the proposed scanner works or establish its size. No emulator UI verification applies to this research-only change.

## Four locked tools — download and operating budget, 2026-10-25

Owner explicitly approved the offline Imposter game after the shortlist clarification. The four locked concepts are now Bill Roulette, Listen to Readings, Scan to PDF and Imposter Game. This supersedes earlier ambiguity about the game.

All download figures below are **provisional engineering planning budgets for marginal compressed release-download size**, not measured APK/AAB deltas. They assume existing Flutter/PDF/OCR infrastructure, Android system TTS (no embedded neural voice model), Google Play services scanner, locally bundled text word packs, code-drawn animation and no large video/image/audio assets. Dependency choices, shrinker behavior, content and actual code affect the result.

| Tool | Added app download planning budget | Additional device storage/data outside that download | Offline behavior | Ongoing API/backend fees under proposed design | Implementation effort |
| --- | --- | --- | --- | --- | --- |
| Bill Roulette | 0.1–0.3 MB | Tiny saved preferences/history if enabled | Yes | None | Low; selection fairness, multitouch limits and motion need care |
| Listen to Readings | 0.2–0.8 MB | Speech engine/voice data may already exist or require separate download; size varies; avoid storing whole rendered audiobooks by default | With a downloaded local voice | None when using a suitable installed local engine | Highest of these four: reading order, chunking, background playback, lifecycle and resume |
| Scan to PDF | 0.4–1.0 MB for integration planning; SDK alone has Google's published ~0.3 MB estimate | Play services scanner components, temporary images and saved PDFs; fixed module size not published in reviewed docs | Once components are available | No scanner API fee | Medium; native result lifecycle, PDF save/share MIME, cancel/cleanup and device compatibility |
| Imposter Game | 0.1–0.5 MB | Word packs included in budget; tiny settings/session state | Yes | None | Low–medium; word-content work, private reveals and recovery |

Shared Tools hub/navigation adds another provisional 0.1–0.4 MB budget, not per tool. The arithmetic range is 0.9–3.0 MB; present this as **roughly 1–3 MB extra download for all four** as a planning envelope, not a promise. It excludes speech/scanner downloads managed outside Studli and the user's output files. Installed app size also differs from compressed download size. No actual release builds were compared.

Runtime costs are qualitative until profiling: chooser/game should need little additional processing; narration has ongoing CPU/battery use while speaking and extraction/OCR when needed; camera/image processing makes scanning the heaviest short burst. No numeric RAM, latency or battery claims are made. The scanner's documented 1.7 GB requirement is total device RAM, not the amount of RAM the feature consumes.

Official sources rechecked: Google's scanner size/init requirements https://developers.google.com/ml-kit/vision/doc-scanner/android ; module storage https://developers.google.com/ml-kit/tips/installation-paths ; free ML Kit APIs https://developers.google.com/ml-kit/guides ; Android TTS engine/voice selection and missing voice data https://developer.android.com/reference/android/speech/tts/TextToSpeech ; per-voice network requirement https://developer.android.com/reference/android/speech/tts/Voice#isNetworkConnectionRequired() .

Native TTS voice quality and language support vary by installed engine and selected voice. A high-quality cloud voice service would change privacy/network/recurring-cost assumptions and is excluded from this budget. Free API/backend operation is not zero developer, testing or maintenance labor. Screen-off playback needs correct native audio/lifecycle integration; no such service currently exists in the inspected app paths.

Research/docs only. Existing successful analyzer/full-suite evidence is from Session 59; no runtime code changed or new release-size measurement, profiling or device QA occurred in this budget turn.

## Owner correction — three-tool budget (current)

Listen to Readings was explicitly dropped during the budget request. Active scope: Bill Roulette, Scan to PDF, Imposter Game. All preceding four-tool statements/totals are historical and superseded.

| Tool | Provisional added release-download budget | Additional storage | Internet | API/backend fees |
| --- | --- | --- | --- | --- |
| Bill Roulette | 0.1–0.3 MB | Tiny preferences/session state | Not needed | None for local implementation |
| Scan to PDF | 0.4–1.0 MB whole-feature planning budget; Google's SDK-only published estimate is ~0.3 MB | Separate Play services components, scan temporary files and retained/exported PDFs | May be required to acquire scanner components; processing on device | No ML Kit scan API fee |
| Imposter Game | 0.1–0.5 MB including modest text word packs | Tiny settings/session state | Not needed | None for local implementation |

Shared Tools screen/navigation: provisional 0.1–0.4 MB, counted once. Combined arithmetic planning range: 0.7–2.2 MB; communicate a rounded conservative budget of roughly **1–2.5 MB extra download**. These are engineering estimates, not observed builds, and exclude separate scanner-module downloads and generated PDFs. No numeric RAM/battery measurements; scanner is the largest transient processing workload, while local chooser/game logic is comparatively light. Implementation and maintenance labor are not included in the no-API-fee statement.

No code, dependencies, manifests, app screens or test changes for this correction.
