# Feedback Collector

A Flutter app for collecting bug reports and user feedback in the field. One
person — the **device owner** — signs in with Google and operates the app;
everyone else simply reports a problem. Everything is stored locally in SQLite,
media and exports are written to the Downloads folder, and the owner must pass
a biometric or device-credential check before any data can leave as a CSV.

Design decisions, the problems that took the longest, and what is deliberately
unfinished are in **[DESIGN_DOCUMENT.md](DESIGN_DOCUMENT.md)**.

---

## Contents

- [What it does](#what-it-does)
- [The two identities](#the-two-identities)
- [Tech stack](#tech-stack)
- [Architecture](#architecture)
- [Folder structure](#folder-structure)
- [Database design](#database-design)
- [Prerequisites](#prerequisites)
- [Setting up Firebase and Google Sign-In](#setting-up-firebase-and-google-sign-in)
- [Running the app](#running-the-app)
- [Running the tests](#running-the-tests)
- [Platform configuration](#platform-configuration)
- [Security measures](#security-measures)
- [Known limitations](#known-limitations)
- [Assignment traceability](#assignment-traceability)

---

## What it does

### The five-screen flow

The mandatory journey is exactly five screens, and the supporting features
(history, export, settings, sign out) hang off a menu in the app bar so they
never insert a sixth step.

| # | Screen | What happens |
|---|---|---|
| 1 | **Google Login** | Firebase Authentication via Google Sign-In. The session persists, so a signed-in owner never sees this screen again until they sign out. |
| 2 | **User Details** | Name, e-mail and contact number of the person reporting the issue, with inline validation. The signed-in owner is shown in the app bar so the two roles stay distinct. |
| 3 | **Bug Description** | A long free-text field with a live character meter and a minimum length, plus the device's make, model, OS, OS version and app version, collected automatically. |
| 4 | **Media Collection** | Images and videos from the gallery or the camera, up to 10 per report and 50 MB each. Thumbnails, sizes, remove, duplicate detection, and validation of the actual file bytes. |
| 5 | **Thank You** | Confirmation, then an automatic return to User Details after a visible countdown, with the form cleared, ready for the next person. |

### Supporting features

* **Feedback history** — every report, searchable by name, e-mail or
  description, filterable by whether it has attachments, sortable by date or
  submitter. Open one to see the full description, device facts and
  attachments. Delete removes the rows, the private files and the public copies
  together.
* **CSV export** — all reports in one file, with the exact columns the
  assignment specifies, written to `Download/FeedbackCollector/Exports`.
  Gated behind a real OS authentication prompt.
* **Settings** — what is stored and where, a one-tap removal of everything the
  app wrote to Downloads, and cleanup of files left behind by abandoned drafts.

---

## The two identities

Mixing these up would be a security bug, so the app keeps them apart everywhere
— in the UI, in the database and in the CSV.

| | Device owner | Feedback submitter |
|---|---|---|
| Who | The person operating the app | The person reporting a problem |
| Authenticates | Yes, with Google | **No** |
| Can read the history | Yes | No |
| Can export | Yes, after a biometric check | No |
| Stored as | `ownerEmail` / `ownerName` on each report | A row in `FeedbackUsers` |
| CSV column | `Device Owner` | `User Details` |

---

## Tech stack

| Area | Choice |
|---|---|
| Framework | Flutter 3.41.4 · Dart 3.11.1 · Material 3 |
| State management | `flutter_bloc` 9.1 · `equatable` 3.0 |
| Database | SQLite via `drift` 2.34 · `drift_flutter` · `sqlite3` 3.5 |
| Dependency injection | `get_it` 9.3 |
| Navigation | `go_router` 17.5 |
| Authentication | `firebase_core` 5.1 · `firebase_auth` 7.0 · `google_sign_in` 7.2 |
| Scoped storage | `media_store_plus` 0.1.3 · `path_provider` · `permission_handler` |
| Biometrics | `local_auth` 3.0 (+ `local_auth_android`, `local_auth_darwin`) |
| Secure storage | `flutter_secure_storage` 11.2 (Android Keystore / iOS Keychain) |
| Media | `image_picker` 1.2 · `video_player` 2.11 |
| CSV & sharing | `csv` 8.0 · `share_plus` 13.3 |
| Device facts | `device_info_plus` 13.3 · `package_info_plus` 10.2 |
| Animation | `flutter_animate` 4.5 + Flutter's own implicit animations |
| Utilities | `uuid` · `intl` · `logger` · `path` · `stream_transform` |
| Testing | `flutter_test` · `bloc_test` 10 · `mocktail` 1.0 · `integration_test` |

---

## Architecture

Clean Architecture, organised feature-first, with one rule enforced
throughout: **the UI never touches SQLite, Firebase or the file system.**

```
┌─────────────────────────────────────────────────────────────┐
│  Presentation        screens and widgets                    │
│                      dispatch events, render state          │
├─────────────────────────────────────────────────────────────┤
│  BLoC                7 BLoCs, immutable Equatable states    │
├─────────────────────────────────────────────────────────────┤
│  Domain              entities · repository interfaces       │
│                      use cases (the business rules)         │
├─────────────────────────────────────────────────────────────┤
│  Data                repository implementations             │
│         ┌───────────────────┬───────────────────────────┐   │
│         │ DatabaseService   │ MediaFileService          │   │
│         │ (the only class   │ PublicStorageService      │   │
│         │  touching Drift)  │ CsvExportService          │   │
│         └───────────────────┴───────────────────────────┘   │
├─────────────────────────────────────────────────────────────┤
│  Platform            SQLite · app-private files            │
│                      MediaStore · Firebase · local_auth     │
└─────────────────────────────────────────────────────────────┘
```

**The seven BLoCs:** `AuthBloc`, `UserDetailsBloc`, `BugDescriptionBloc`,
`MediaCollectionBloc`, `FeedbackSubmissionBloc`, `FeedbackHistoryBloc`,
`ExportBloc`. Every visible control reacts to BLoC state; `setState` is used
only for local visuals such as an animation controller or a countdown label.

**Errors** are values, not exceptions. Everything fallible returns
`Result<T>` — `Success` or `FailureResult` — carrying a sealed `Failure` with a
user-safe `message` and a separate `debugDetail` that only reaches the log.

---

## Folder structure

```
lib/
├── app/
│   ├── app.dart                    root widget, theme, blocs, router
│   ├── configuration/app_config.dart   compile-time configuration
│   ├── router/                     go_router, routes, flow guards
│   └── theme/                      colours, typography, spacing, theme
├── config/
│   └── dependency_injection.dart   get_it registrations
├── core/
│   ├── errors/failures.dart        sealed Failure hierarchy
│   ├── helpers/validators.dart     pure, Flutter-free validation
│   ├── services/                   logger, device info, biometrics,
│   │                               secure storage, permissions,
│   │                               notifications
│   ├── utils/result.dart           Result<T>
│   └── widgets/                    app-wide widgets (snackbar)
├── data/
│   ├── database/
│   │   ├── app_database.dart       @DriftDatabase, migrations, pragmas
│   │   ├── database_service.dart   ← the only door into the database
│   │   └── tables/                 FeedbackUsers, BugReports, MediaAttachments
│   ├── models/feedback_record.dart data-layer composite, sort/filter enums
│   ├── repositories/               Firebase auth, local feedback
│   └── services/                   media files, public storage, CSV,
│                                   file signatures, media picker
├── domain/
│   ├── entities/                   DeviceOwner, SubmitterDetails,
│   │                               DeviceSnapshot, MediaAttachment,
│   │                               FeedbackEntry, SubmissionOutcome
│   ├── repositories/               interfaces the data layer implements
│   └── usecases/                   submit, export, attach, manage history
├── features/
│   ├── authentication/             Screen 1 + splash
│   ├── user_details/               Screen 2
│   ├── bug_description/            Screen 3
│   ├── media_collection/           Screen 4
│   ├── feedback_submission/        Screen 5 + the draft BLoC
│   ├── feedback_history/           history list + report detail
│   ├── export/                     export sheet + ExportBloc
│   └── settings/                   storage disclosure and controls
├── shared/widgets/                 reusable buttons, fields, cards
└── main.dart                       bootstrap, error handlers, Firebase

test/
├── helpers/test_doubles.dart       fixtures, fakes, in-memory database
├── unit/                           11 suites, 228 tests
└── widget/                         Screen 5 (13 tests)
integration_test/
└── feedback_flow_test.dart         end-to-end data path (needs a device)
```

### Files worth reading first

| File | Why |
|---|---|
| `lib/data/database/database_service.dart` | Every database operation, with transactions and cascade coordination |
| `lib/data/repositories/local_feedback_repository.dart` | The authorisation guards and the dual-tier storage ordering |
| `lib/domain/usecases/export_feedback.dart` | The three gates in front of an export |
| `lib/data/services/csv_builder.dart` | Exact headers, escaping, formula-injection neutralisation |
| `lib/data/services/media_file_service.dart` | Validating an untrusted file before it is kept |
| `lib/data/services/public_storage_service.dart` | MediaStore, and the iOS equivalent |

---

## Database design

Schema version 1. Three tables, with foreign keys enforced and cascading
deletes.

```
FeedbackUsers                     BugReports                        MediaAttachments
─────────────                     ──────────                        ────────────────
id            TEXT PK (36)  ┌────▶ id               TEXT PK (36) ┌──▶ id            TEXT PK (36)
name          TEXT          │     userId           TEXT FK ──────┘    bugReportId   TEXT FK
email         TEXT (idx)    └─────                                    filePath      TEXT
contact       TEXT                description      TEXT               fileName      TEXT
createdAt     DATETIME            deviceManufacturer TEXT             mediaType     TEXT (enum)
                                  deviceModel      TEXT               fileSize      INTEGER
                                  operatingSystem  TEXT               publicUri     TEXT NULL
                                  osVersion        TEXT               publicFileName TEXT NULL
                                  appVersion       TEXT               createdAt     DATETIME
                                  ownerEmail       TEXT
                                  ownerName        TEXT NULL
                                  createdAt        DATETIME (idx)
```

* **Ids are app-generated UUID v4**, so a report id exists before the row does
  and can be used for file names and for duplicate-submission detection.
* **`PRAGMA foreign_keys = ON`** on every open, in `beforeOpen` — SQLite
  ignores foreign keys without it. There is a test that asserts an orphaned
  attachment insert is rejected.
* **`PRAGMA journal_mode = WAL`** on creation.
* **Cascade deletes** from report to attachments; the submitter row is removed
  when no report references it any more.
* **One transaction per submission**: user, report and all attachment rows, or
  none of them.
* **Binary data is never stored in SQLite** — only paths and metadata.
* **Attachment queries avoid N+1**: the list query fetches all attachments for
  the matched reports in one extra query and groups them in memory.
* Migrations use Drift's `MigrationStrategy`. A downgrade throws rather than
  silently corrupting data. v1 is the first published version, so there is no
  upgrade path yet.

---

## Prerequisites

* **Flutter 3.41.4** or newer on the stable channel ([install
  guide](https://docs.flutter.dev/get-started/install))
* **Android**: Android Studio or the command-line SDK tools, API 36, and a
  device or emulator running **API 24 or newer** (the floor for the system
  biometric prompt)
* **iOS**: Xcode 15+, CocoaPods, and **iOS 15 or newer**
* A **Firebase project** (free tier is enough)

Check the toolchain with:

```powershell
flutter doctor
```

---

## Setting up Firebase and Google Sign-In

The app does **not** ship Firebase credentials, and it does not invent them.
Without the config files it still builds and runs: the login screen shows a
"Setup required" notice and disables the sign-in button rather than crashing.

### 1. Create the project

1. Open the [Firebase console](https://console.firebase.google.com/) and create
   a project.
2. Go to **Authentication → Sign-in method** and enable the **Google**
   provider.

### 2. Register the Android app

1. **Project settings → Your apps → Add app → Android.**
2. Package name: **`com.remoteward.feedback_app`** (must match exactly).
3. Add your signing certificate fingerprints. Google Sign-In returns **no ID
   token** without them, which is the single most common cause of a sign-in
   that opens and then silently fails.

   Debug SHA-1 and SHA-256:

   ```powershell
   keytool -list -v -alias androiddebugkey -keystore "$env:USERPROFILE\.android\debug.keystore" -storepass android -keypass android
   ```

   For a release build, run the same command against your release keystore and
   add those fingerprints too.
4. Download **`google-services.json`** and save it as
   **`android/app/google-services.json`**. The file is git-ignored; a template
   is committed as `google-services.json.example`.

### 3. Register the iOS app (optional)

1. **Add app → iOS**, bundle id **`com.remoteward.feedbackApp`**.
2. Download **`GoogleService-Info.plist`** into `ios/Runner/` and add it to the
   Runner target in Xcode. Git-ignored; see
   `GoogleService-Info.plist.example`.
3. Copy the `REVERSED_CLIENT_ID` from that file and add it as a URL scheme
   (**Xcode → Runner → Info → URL Types**). Google Sign-In cannot return to the
   app without it.

### 4. Provide the server client id

Android's Credential Manager needs the **Web application** OAuth client id to
return an ID token. Find it under **Google Cloud console → APIs & Services →
Credentials → OAuth 2.0 Client IDs → Web client (auto created by Google
Service)**, then pass it at build time:

```powershell
flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_CLIENT_ID.apps.googleusercontent.com
```

It is passed as a define rather than committed so that no project identifier
lives in the repository. There is no secret in it — it is a public client id —
but keeping it out keeps the choice explicit.

---

## Running the app

```powershell
flutter pub get
```

```powershell
dart run build_runner build --delete-conflicting-outputs
```

```powershell
flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_CLIENT_ID.apps.googleusercontent.com
```

Release build:

```powershell
flutter build apk --release --dart-define=GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_CLIENT_ID.apps.googleusercontent.com
```

> The release build is currently signed with the debug keys so that
> `flutter run --release` works for review. Replace `signingConfig` in
> `android/app/build.gradle.kts` with a real one before distributing anything.

---

## Running the tests

```powershell
flutter test
```

```powershell
flutter analyze
```

```powershell
dart format --set-exit-if-changed .
```

The integration test drives the whole data path against real SQLite, the real
file system and, on Android, the real MediaStore. It needs a connected device:

```powershell
flutter test integration_test/feedback_flow_test.dart
```

### If `flutter test` fails before any test runs (Windows)

The `sqlite3` package downloads a prebuilt native library through its build
hook, and Dart on Windows sometimes cannot validate GitHub's certificate
([dart-lang/sdk#52266](https://github.com/dart-lang/sdk/issues/52266)). The
error mentions a `HandshakeException`. Fetch the library out of band and seed
the hook's cache:

```powershell
Invoke-WebRequest https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-3.5.2/sqlite3.x64.windows.dll -OutFile "$env:TEMP\sqlite3.dll"
```

Then compute its SHA-256, check it against the matching entry in
`sqlite3/lib/src/hook/asset_hashes.dart` in the pub cache, and copy it to
`.dart_tool/hooks_runner/shared/sqlite3/build/download-<first 8 of hash>/sqlite3.dll`.

---

## Platform configuration

### Android

`minSdk 24` · `targetSdk` from the Flutter tooling · `compileSdk` likewise.

**24** is the floor because `BiometricPrompt` — the only way to get a genuine
system authentication prompt — does not exist below it, and the assignment
requires one in front of the export.

Behaviour differs across three bands, and the code handles each:

| Android | Writing to Downloads | Reading media | Permissions needed |
|---|---|---|---|
| 9 and below (≤ 28) | Direct file write | Direct file read | `WRITE_EXTERNAL_STORAGE` (capped at `maxSdkVersion="28"`) |
| 10 (29) | Direct write, with the legacy-storage flag | Direct read | `WRITE_EXTERNAL_STORAGE` + `REQUEST_LEGACY_EXTERNAL_STORAGE` |
| 11–12 (30–32) | **MediaStore** | `READ_EXTERNAL_STORAGE` (capped at `maxSdkVersion="32"`) | None for writing |
| 13+ (33+) | **MediaStore** | System photo picker returns the item directly | **None** |

Declared permissions, and why each one is there:

* `USE_BIOMETRIC` — the export prompt.
* `CAMERA` — capturing a photo or clip on the spot. Declared
  `required="false"`, so a device without a camera still works.
* `WRITE_EXTERNAL_STORAGE` with `android:maxSdkVersion="29"` — only for the
  legacy direct-write path.
* `READ_EXTERNAL_STORAGE` with `android:maxSdkVersion="32"` — only for reading
  back a public copy on older systems.
* **Not** `MANAGE_EXTERNAL_STORAGE`. The app never needs access to files it did
  not create.
* **Not** `READ_MEDIA_IMAGES` / `READ_MEDIA_VIDEO`. On API 33+ the system photo
  picker hands back the chosen item, so broad media access is unnecessary.

Other configuration:

* `MainActivity` extends **`FlutterFragmentActivity`**, not `FlutterActivity` —
  `BiometricPrompt` is a fragment and fails at runtime without a
  `FragmentActivity` host.
* `allowBackup="false"`, `fullBackupContent="false"` and
  `dataExtractionRules` exclude the database, files and preferences from cloud
  backup and device-to-device transfer. Collected feedback is other people's
  personal data and should not ride along to a new phone.
* `usesCleartextTraffic="false"`.
* R8 is on for release, with ProGuard keep rules for the Gson reflection that
  `media_store_plus` relies on.
* The Google Services Gradle plugin is applied **only if
  `google-services.json` exists**, so the project builds without credentials.

### iOS

`IPHONEOS_DEPLOYMENT_TARGET = 15.0` (required by the current Firebase SDKs).

`Info.plist` carries `NSFaceIDUsageDescription`,
`NSPhotoLibraryUsageDescription`, `NSCameraUsageDescription` and
`NSMicrophoneUsageDescription`, each saying why the app needs it, plus
`NSAppTransportSecurity` with `NSAllowsArbitraryLoads` set to `false`.

**MediaStore is Android-only.** There is no public Downloads folder on iOS, so
the equivalent is the app's `Documents` directory made visible in the Files app
through `UISupportsDocumentBrowser` and `LSSupportsOpeningDocumentsInPlace`,
plus the share sheet. Files there are reachable by the owner but not by other
apps, which is a *different* exposure model from Android's — not a better or
worse one.

---

## Security measures

Measured against [OWASP
MASVS](https://mas.owasp.org/MASVS/) as a reference, not a certification.

**Authentication and authorisation**

* Google Sign-In through the official SDK. The app never sees or stores a
  Google password, and implements no password storage of its own.
* The Firebase auth stream is the single source of truth. No local "logged in"
  flag is trusted.
* `requireFreshOwner()` re-validates the token with `getIdToken(true)` before
  every sensitive operation — submitting, exporting, sharing. A revoked session
  stops working even if the UI has not caught up.
* Authorisation is enforced **inside the repository**, not only by navigation
  guards, so a deep link or a stale widget cannot read data.
* Tokens never reach the logs.

**Data at rest**

* Reports and media live in app-private storage, inside the OS sandbox.
* Excluded from cloud backup and device transfer.
* Small sensitive values (owner identity, the storage-notice acknowledgement)
  go to the Android Keystore / iOS Keychain via `flutter_secure_storage`, with
  `first_unlock_this_device` accessibility and iCloud sync off.
* **The database is not encrypted.** See [Known
  limitations](#known-limitations) — this is stated rather than implied.
* No encryption key is hard-coded, and none is kept in `SharedPreferences`.

**Files**

* The private copy is always the source of truth; the public copy is a
  convenience and can be removed at any time.
* File **type is checked from the bytes** (magic numbers / ISO-BMFF brands),
  not from the name or a supplied MIME type.
* Size limits are checked before the file is read.
* Names are generated (UUID + a validated extension), so path traversal,
  overwriting and encoding tricks in a picked file name cannot matter. Writes
  are confirmed to stay inside the media directory.
* Public file names never contain the submitter's name.
* Files go to `Download`, not `Pictures`/`DCIM`, so screenshots of other
  people's problems do not appear in the device gallery.
* Orphaned media from abandoned drafts can be swept up from Settings.

**Database**

* Every query is parameterised through Drift. There is a test that feeds
  `'; DROP TABLE bug_reports; --` into the search box and asserts the table is
  still there.
* `LIKE` wildcards in a search term are stripped rather than passed through.
* Validation runs again at the repository boundary, not only in the UI.
* Foreign keys are enforced; deletions cascade; writes are transactional.

**CSV**

* Cells beginning with `=`, `+`, `-`, `@`, tab or carriage return — including
  behind leading whitespace, and in multi-line cells — are prefixed with `'`
  so a spreadsheet cannot execute a submitter's text. Covered by eight tests,
  including DDE and `HYPERLINK` payloads.
* Fields are escaped per RFC 4180, with CRLF record separators and a UTF-8 BOM
  so Excel reads accented names correctly.
* Control characters are stripped (tab, LF and CR survive).
* Export requires authentication; nothing is read from the database until the
  prompt has been passed.
* The owner is told, on the export sheet and in Settings, that an exported file
  is no longer protected by the app.

**Biometrics**

* A genuine OS prompt via `local_auth`. The app draws no fingerprint UI of its
  own and stores no biometric data.
* `biometricOnly: false`, so a device PIN, pattern or password is accepted —
  the assignment asks for "fingerprint/password".
* Cancellation, failure, lockout, no hardware and no enrolled credential are
  distinguished and each gets an actionable message. Any of them stops the
  export.
* Biometrics authorise the export; they do **not** encrypt the database, and
  nothing in the app claims they do.

**Network and logging**

* Firebase and Google Sign-In over HTTPS through the official SDKs. TLS
  verification is never disabled; there is no cleartext fallback. The app makes
  no other network requests, and feedback is never uploaded anywhere.
* A redacting logger masks e-mail addresses, phone numbers and token-like
  values before anything is written, raises the level in release builds, and
  drops stack traces there. Tested.
* Users see plain messages; internal exceptions and stack traces never reach
  the UI.

---

## Known limitations

Stated plainly, because a security claim that is not true is worse than an
absent one.

1. **The database is not encrypted at rest.** `sqlcipher_flutter_libs` is now
   an end-of-life no-op package, and wiring SQLCipher through the `sqlite3`
   build hook properly — with key management and a migration for existing
   plaintext databases — was more than this timebox allowed. The app relies on
   the OS sandbox, backup exclusion and the platform keystore instead. A rooted
   or jailbroken device, or one with full-disk encryption off, can read the
   database file.
2. **Google Sign-In, the biometric prompt and MediaStore writes have not been
   run on hardware.** They are implemented against the real SDKs and
   unit-tested with the platform mocked, but there was no Android device or
   emulator in the environment this was built in. Treat them as *implemented,
   unverified on hardware*.
3. **The integration test has never been executed.** It compiles and analyses
   clean; running it needs a device.
4. **Widget tests cover Screen 5 only** (13 tests, including the auto-redirect
   timer and its cancellation). Screens 1–4, History, Settings and the export
   sheet have no widget tests.
5. **No penetration testing has been carried out.** The security work above is
   design and code review plus automated tests, nothing more. The app is not
   claimed to be free of vulnerabilities.
6. **Public copies in Downloads are readable by any app on the device.** That
   is the assignment's requirement, mitigated and disclosed rather than
   avoided — see DESIGN_DOCUMENT.md.
7. **A phone number exports as `'+233 20 123 4567`**, with a leading
   apostrophe. Neutralising a leading `-`/`+` is what stops formula injection,
   and the apostrophe is the accepted cost.
8. **Dark mode contrast is theorised, not measured.** The tokens were chosen
   for AA contrast but have not been checked with a contrast tool, and the app
   has not been driven with TalkBack or VoiceOver.
9. **The release build is debug-signed** so that `flutter run --release` works
   for review.
10. **Videos show a type icon, not a generated frame.** Extracting one would
    decode on the UI isolate for the sake of a decoration.

---

## Assignment traceability

One row per mandatory requirement.

| # | Requirement | Implemented in | Covered by | Status |
|---|---|---|---|---|
| 1 | Clean, professional, animated UI inspired by modern design trends | `lib/app/theme/*`, `lib/shared/widgets/*`, every `features/*/presentation` | Screen 5 widget tests; patterns documented in DESIGN_DOCUMENT.md | Complete |
| 2 | Google Sign-In via Firebase Authentication; only the authenticated owner can collect | `data/repositories/firebase_auth_repository.dart`, `features/authentication/*`, `app/router/app_router.dart` | `test/unit/auth_bloc_test.dart`; authorisation tests in `local_feedback_repository_test.dart` | Implemented, unverified on hardware |
| 3 | BLoC architecture with `flutter_bloc`; all UI reacts to events and state | 7 BLoCs under `features/*/bloc/` | `auth_bloc_test`, `user_details_bloc_test`, `bug_description_bloc_test`, `media_collection_bloc_test`, `feedback_submission_bloc_test`, `feedback_history_bloc_test`, `export_bloc_test` (69 tests) | Complete |
| 4 | Local SQL database, a dedicated database service layer, DI via get_it | `data/database/database_service.dart`, `data/database/app_database.dart`, `config/dependency_injection.dart` | `test/unit/database_service_test.dart` (23 tests) | Complete |
| 5 | Media **and** the CSV stored in Downloads, preferably via MediaStore | `data/services/public_storage_service.dart`, `data/services/csv_export_service.dart`, `data/repositories/local_feedback_repository.dart` | Ordering and failure tests in `local_feedback_repository_test.dart`; integration test | Implemented, unverified on hardware |
| 6 | Five screens in order, Thank You auto-returning to User Details | `features/authentication/presentation/login_page.dart`, `user_details`, `bug_description`, `media_collection`, `feedback_submission/presentation/thank_you_page.dart`; guards in `app_router.dart` | `test/widget/thank_you_page_test.dart` (13 tests, incl. the countdown, single navigation, cancellation on dispose, cleared draft) | Complete |
| 7 | CSV export with the five named columns, behind a biometric/password check | `data/services/csv_builder.dart`, `domain/usecases/export_feedback.dart`, `core/services/biometric_auth_service.dart` | `csv_builder_test.dart` (30 tests incl. exact headers and injection), `export_feedback_test.dart` (13 gate-order tests), `export_bloc_test.dart` | Complete in code; the OS prompt itself unverified on hardware |
| 8 | Submission: repository, brief document, e-mail to info@remoteward.com | `README.md`, `DESIGN_DOCUMENT.md`, `SUBMISSION_EMAIL.md` | — | Ready to send |

---

## Licence

Written as a hiring assignment for Remoteward. No licence granted beyond
review of the submission.
