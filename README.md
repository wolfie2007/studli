# Studli

Studli is an Android study library built with Flutter. Subjects, PDFs, images,
notes, annotations, favorites, exams and schedules live in private local storage.
Search uses on-device extraction and bundled Latin OCR; handwriting and formula
recognition are best effort. Google Classroom is optional and requires Google
OAuth configuration and a real Google account. Downloads stay available offline;
disconnecting must not delete local study materials.

Classroom PPTX and DOCX saves use Google Drive's server-side copy conversion,
then export the temporary Google document as PDF. The first Office save requests
the additional `https://www.googleapis.com/auth/drive` scope for the connected
account; include this scope in the Google OAuth consent configuration. Ordinary
Classroom/PDF access retains its read-only scopes. Background work never opens
consent UI. Temporary copies use a private My Drive destination and app markers
for cleanup; Office source bytes are never downloaded/re-uploaded for conversion.
Standard Google PDF exports are limited to 10 MB of output.

Portable backups support plain ZIP and optional passphrase encryption. Keep the
passphrase separately: it cannot be recovered. Android automatic backup and device
transfer are disabled. Schema and backup ownership, migration contracts, current
verification and outstanding limitations are tracked in
[the remediation tracker](docs/audits/STUDLI_REMEDIATION_TRACKER.md),
[the audit specification](docs/audits/STUDLI_FULL_AUDIT.md) and
[project state](PROJECT_STATE.md). Historical session results are dated evidence,
not approval of the current build or visual design.

## Reproducible development

Supported toolchain: Flutter **3.47.7**, Dart **3.13.5**, JDK **17**, Gradle
**9.3.1**, Android Gradle Plugin **9.1.0**; min Android API **26**, compile/target
SDK **36** from the pinned Flutter installation. Commit and resolve
`pubspec.lock`; CI uses `flutter pub get --enforce-lockfile`.

The workspace uses `D:/SDK/flutter`, `D:/SDK/android` and
`D:/SDK/java/jdk-17.0.20.1+1`. Start a preview with `dev.ps1`. Verify in PowerShell:

```powershell
$env:JAVA_HOME = 'D:/SDK/java/jdk-17.0.20.1+1'
$env:ANDROID_HOME = 'D:/SDK/android'
$env:Path = "D:/SDK/flutter/bin;$env:JAVA_HOME/bin;$env:ANDROID_HOME/platform-tools;$env:Path"
$env:JAVA_TOOL_OPTIONS = '-Djdk.net.unixdomain.tmpdir=D:/SDK/java-temp -Djava.io.tmpdir=D:/SDK/java-temp'
flutter config --jdk-dir "$env:JAVA_HOME"
flutter pub get --enforce-lockfile
flutter analyze
flutter test
Push-Location android
try { ./gradlew.bat :app:testDebugUnitTest } finally { Pop-Location }
flutter build apk --debug --no-pub
```

The JDK command sets Flutter's Java preference explicitly; otherwise an installed
Android Studio JBR can take priority over `JAVA_HOME`. Clear that preference with
`flutter config --jdk-dir=` when returning to the prior automatic selection.

Run native/device integration tests **only on a disposable AVD clone**. Flutter
integration deployment can remove installed package data even when the test
selects an isolated storage directory. Never run deployment tests against the
normal QA library. Audit sections 8.6-8.7 record the previous loss and limited
recovery. Preserve database, file and archive backups and verify recoverability
before migration testing. Scripts under `scripts/` are opt-in diagnostics;
inspect their fixture writes, device selection, external `D:/_ref/navpill-tools`
dependencies and system-setting changes before running them. Do not run fixture
reset scripts on the normal library. Restore changed device settings in `finally`.

## Signing and delivery

Production release APKs and all release bundles require `android/key.properties`
with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`. Keep that file and
the keystore outside version control and use approved secret storage in CI.
Missing signing credentials fail the release task. For an intentional local
development APK, set `$env:ORG_GRADLE_PROJECT_studliDevelopmentRelease='true'`
before `flutter build apk --release`, and remove it afterward. This opt-in never
permits a development-signed release bundle. Check the actual certificate with
Android SDK `apksigner verify --print-certs <apk>` before distributing anything.
Existing APKs and historical build results are not production release evidence.

CI runs analysis, all Dart tests (including migration regressions), native unit
tests, a fresh debug build and a missing-signer rejection check, retaining test
diagnostics and merged manifests. Real OAuth, launcher/alarm delivery, physical
device profiling and production certificate validation require their respective
environments and are reported separately. CI also queries OSV for every hosted
Pub dependency using `scripts/check_dependency_advisories.ps1` and retains its
dated report. The native Gradle dependency inventory requires its own advisory
review; the Pub scan does not certify native dependencies.
