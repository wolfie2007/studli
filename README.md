# Studli

Studli is an offline-first Android study library built with Flutter. Its current UI/UX and visual direction were rejected by the user and need substantial redesign; this repository should not be presented as polished or ready for launch.

## What the source contains

Local onboarding and subjects; private PDF/image imports; notes and drafts; offline indexing, search and bundled Latin OCR; PDF/image readers; favorites and bulk organization; optional local backup reminders; and portable ZIP backup/restore. Indexing pauses while the app is inactive and resumes when reopened. Handwriting and formula OCR are best effort. Backups are unencrypted. There is no account, cloud sync, chatbot or gamification.

See [current status and validation limits](LIVE-AUDIT.md) before relying on any feature or build claim. Product requirements and decisions are collected in [APP_UX_QUESTIONNAIRE.md](APP_UX_QUESTIONNAIRE.md). The [motion implementation notes](MOTION.md) describe app motion behavior, not visual design approval.

## Development

The repository targets Android with Flutter. Local SDK paths and build commands depend on the developer machine; see `dev.ps1` and `.vscode/launch.json` for this workspace's preview setup. Run the existing Flutter checks and builds sequentially, using the SDK configured on your machine.

## Build and release status

`dist/Studli-1.0.0.apk` is a development-signed 2026-10-11 build and predates the later source updates. A separate `build/` release APK was built and exercised on 2026-10-12; it is also development-signed. No production signing key is configured. Do not distribute either as a production release. The user stopped further APK/release builds on 2026-10-12.
