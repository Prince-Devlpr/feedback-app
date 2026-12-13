# Feedback Collector — Design Document

A short account of the decisions behind the app, the problems that took the
most time, and what I would do next. The full setup and architecture reference
lives in [README.md](README.md).

---

## 1. Design choices

### The two identities

The single decision that shaped everything else: this app has **two different
people** in it, and confusing them would be a security bug rather than a
cosmetic one.

* The **device owner** signs in with Google, operates the app, and is the only
  person who may read, delete or export anything.
* The **feedback submitter** is whoever is reporting a problem. They type their
  name, e-mail, contact number and description, and attach screenshots. They
  never authenticate.

So the owner's identity is captured once at sign-in and stamped onto every
report (`ownerEmail`, `ownerName`), while the submitter's details are plain
collected data. Screen 2 shows the owner's account in a chip in the app bar and
labels the form as being about "the person reporting the issue", because a
volunteer handed the phone at a user-testing session would otherwise type their
own details into it. The CSV keeps the two in separate columns for the same
reason.

### Architecture

Clean Architecture, feature-first, with a strict rule: **the UI never touches
SQLite, Firebase or the file system.** A screen dispatches a BLoC event; the
BLoC calls a use case; the use case calls a repository; the repository is the
only thing that talks to `DatabaseService`, `MediaFileService` and
`PublicStorageService`.

```
presentation → bloc → usecase → repository → service → (SQLite | files | Firebase)
```

Two consequences worth stating:

* **`DatabaseService` is the only class that touches `AppDatabase`.** The
  assignment asks for a dedicated database service layer, and having exactly
  one door into the database is what made the transaction and cascade-delete
  behaviour testable in isolation (`test/unit/database_service_test.dart`).
* **Authorisation lives in the repository, not the router.** Every read, write
  and delete calls `_requireOwner()` first, and `submit`/`export` go further
  and re-check the Firebase token with `requireFreshOwner()`. A navigation
  guard can be bypassed by a deep link or a widget that outlived a sign-out;
  this check cannot. There is a test for each of those paths.

Errors never escape as exceptions. Everything returns `Result<T>` with a sealed
`Failure` hierarchy, where every `Failure` carries a `message` that is safe to
show a person and a separate `debugDetail` that only reaches the log.

### State management

Seven BLoCs, one per feature, with immutable `Equatable` states. `setState` is
used only for genuinely local visuals — an animation controller, a countdown
label — never for application state.

Two patterns recur and are worth naming:

* **One-shot signals.** `UserDetailsState.accepted`, `BugDescriptionState
  .accepted` and `FeedbackHistoryState.deletedReportId` are set on one emission
  and cleared on the next, because a flag that stays `true` makes a rebuild
  navigate a second time. `copyWith` resets them by default, which is the
  unusual-looking part of those classes.
* **Validation separated from display.** The state knows the error for every
  field at all times, but `visibleError(field)` only returns it once the field
  has been left or Continue has been pressed. A form that turns red while you
  are still typing the first letter is hostile.

Search uses `debounce(280ms).switchMap(...)` so typing produces one query per
pause, and a slow earlier response cannot overwrite a newer list.

### Storage: two tiers, on purpose

This is the one place where the assignment and the security preferences pull in
opposite directions, so it is worth being explicit.

The assignment requires media **and** the CSV export to be written to the
**Downloads folder, preferably via MediaStore**. That folder is outside the
app's sandbox: anything written there is readable by every app on the device
and by anyone holding the phone. The data in question is other people's names,
e-mail addresses, phone numbers and screenshots.

Rather than pick one side, the app does both and makes the exposure visible:

| | Private copy | Public copy |
|---|---|---|
| Where | `<app support>/media/`, `<app support>/exports/` | `Download/FeedbackCollector/{Media,Exports}` |
| Role | **Source of truth** — history, previews and sharing all read this | Required by the assignment; convenience for the owner |
| Protected by the app sandbox | Yes | No |
| Removable | With the report | One tap in Settings, any time |

And the mitigations around it:

* **Ordering.** The public copy is written **only after the database
  transaction commits**, so a failed save can never leave a file in Downloads
  for a report that does not exist. There is a test that forces the transaction
  to fail and asserts nothing was written.
* **Failure is not fatal.** If MediaStore refuses, the report and its private
  copy are kept, and the owner gets a non-blocking warning. An attachment is
  never lost because the public write failed.
* **Names leak nothing.** Public files are named
  `feedback_<first 8 of report id>_<n>.<ext>` — never the submitter's name,
  because that file name is world-readable.
* **`Download`, not `Pictures`.** Writing to `Pictures`/`DCIM` would publish
  other people's screenshots into the device gallery. `Download` keeps them out
  of it.
* **Disclosed, not buried.** A first-run dialog explains in plain words, before
  the first copy is written, that files in Downloads are not protected by the
  app. The same explanation and a "Remove copies from Downloads" action sit in
  Settings. Deleting a report removes both copies.

On iOS there is no MediaStore. The equivalent is the app's `Documents`
directory exposed through the Files app (`UISupportsDocumentBrowser` and
`LSSupportsOpeningDocumentsInPlace` in `Info.plist`), plus the share sheet.
That is a different exposure model, and the code says so where it branches.

### UI

Material 3 with a design system in `lib/app/theme/`: colour tokens, a type
scale, and spacing, radius, elevation and duration constants. Nothing hard-codes
a colour or a magic padding.

The patterns are drawn from what current onboarding and upload flows on
[Mobbin](https://mobbin.com/) do, adapted rather than copied:

| Screen | Pattern it borrows |
|---|---|
| Login | Full-bleed gradient with a soft aurora wash, logo and copy stacked centre, one branded provider button — the standard single-provider sign-in screen |
| User Details | Sectioned card form, floating labels, inline validation under the field, a sticky primary action, and an account chip in the app bar |
| Bug Description | Large free-text area with a live character meter, and a read-only "detected device" card with a shimmer placeholder while it loads |
| Media Collection | Dashed-outline empty state as the primary call to action, then attachment rows with thumbnail, size and a remove affordance; a bottom sheet of capture options |
| Thank You | Centre-stage animated tick, a short summary card, one primary action, and a visible auto-advance countdown |
| History | Searchable list with filter chips and a sort menu, avatar-led rows, metadata pills, and distinct empty states for "nothing yet" and "nothing matches" |

The logo and the Google mark are **drawn with `CustomPainter`** rather than
bundled as assets, which keeps the repository free of third-party brand files.
`AuroraBackground` uses layered gradients rather than `BackdropFilter`, because
a real blur costs a GPU pass on every frame for a decoration.

Animations respect `MediaQuery.disableAnimations`: page transitions fall back to
a plain fade, and the success tick draws itself already complete. Image previews
decode at `cacheWidth` matched to their display size instead of full
resolution, and every `Image.file` has an `errorBuilder`, because a file deleted
from Downloads by hand must not throw inside `build`.

---

## 2. Challenges faced

### SQLCipher is not usable in this stack — and saying so plainly

I wanted at-rest encryption for the database. The usual route,
`sqlcipher_flutter_libs`, now resolves only to `0.7.0+eol`: a package whose own
README says it no longer does anything. The current `sqlite3` package can fetch
a SQLCipher or SQLite3MultipleCiphers binary through its build hook, but wiring
that in means overriding the native library for every target, carrying a
`PRAGMA key` through database opening, and taking on a key-management story —
and a half-working encryption layer is worse than an honest unencrypted one,
because it invites you to stop thinking about the sandbox.

So the database is **not** encrypted, and the app does not pretend otherwise.
It relies on the OS app sandbox, excludes the database and media from cloud
backups and device transfer (`data_extraction_rules.xml`,
`allowBackup="false"`), and keeps the few small sensitive values in the
platform keystore via `flutter_secure_storage`. This is written up as a known
limitation in the README rather than glossed over.

### MediaStore's temp-file contract

`media_store_plus` is the right tool for writing into `Download` on Android 10+,
but `MediaStore.saveFile` **deletes the file it is handed**. Pointing it at the
app-private copy would have moved the source of truth into Downloads — the
exact opposite of the intent. Reading the plugin's source was the only way to
find this. The fix: stage a throwaway copy in the cache directory, hand
MediaStore the staging path, and delete the staging file in a `finally` block.

Below API 30 the same plugin does a direct `File.copy` instead, which needs
`WRITE_EXTERNAL_STORAGE`. Hence `android:maxSdkVersion="28"`-style capping in
the manifest and the Android-10 legacy-storage flag, rather than one permission
declared unconditionally.

### local_auth 3.x changed shape

I first wrote the biometric service against `PlatformException` string codes
and the old rich `AndroidAuthMessages`. local_auth 3 throws a typed
`LocalAuthException` with a `LocalAuthExceptionCode` enum, and the message
classes lost most of their fields. Rewriting against the installed source got
an exhaustive `switch` over every code, which is how "no device lock set up"
and "locked out after too many attempts" ended up as distinct, actionable
messages instead of one generic failure.

The assignment says "fingerprint/password", so `biometricOnly: false` — a
device PIN or pattern is accepted. That is a deliberate widening: it is what
makes the feature usable on a device with no enrolled fingerprint, and it is
still a real OS authentication rather than a screen the app drew itself.

### Running tests on a machine that cannot download SQLite

`flutter test` on Windows failed before a single test ran: the `sqlite3`
package downloads a prebuilt DLL through its build hook, and Dart's TLS stack
could not validate GitHub's certificate on this machine
([dartbug.com/52266](https://github.com/dart-lang/sdk/issues/52266)). The
workaround was to fetch the DLL out of band, verify its SHA-256 against the
hash the package itself expects, and seed the hook's cache directory. Worth
recording because anyone cloning this on Windows may hit the same wall; the
README has the steps.

### Writing tests that told me something I did not know

Two tests changed the production code rather than the other way round:

* `DatabaseService` enforces 36-character ids, which the tests hit immediately.
  Checking whether `_deriveUserId` could overflow that limit when it appends to
  a UUID is how I confirmed it already truncates correctly.
* `LocalFeedbackRepository.submit` originally checked only that the required
  fields were non-empty, so a nine-character description reached the database
  even though every screen rejects it. It now runs the same `Validators` the UI
  does. The use case validates too; both layers do it, because "the caller
  already checked" is the assumption that eventually turns out to be false.

### The redirect timer

Screen 5 navigates on a timer, which is a small amount of code and a
surprisingly large number of ways to go wrong: firing after disposal, firing
alongside the button, firing twice. It ended up as an idempotent
`_goToNextEntry()` behind a `_hasNavigated` flag, with both timers cancelled in
`dispose`, and six widget tests covering exactly those cases — including one
that tears the page down mid-countdown and asserts no navigation happened.

---

## 3. With more time

Roughly in the order I would pick them up.

1. **Finish the widget and integration coverage.** 241 unit and widget tests
   pass, and the integration test compiles, but it has never been executed —
   there is no Android device or emulator in the environment I built this in.
   Widget tests exist for Screen 5 only. Screens 1–4, History, Settings and the
   export sheet need the same treatment, and the integration test needs a real
   run on a device.
2. **Verify the three platform flows on hardware.** Google Sign-In, the
   biometric prompt and MediaStore writes are implemented against the real SDKs
   but have not been run on a device or emulator. Until they have, they are
   "implemented, unverified on hardware" and nothing in this repository should
   be read as claiming more.
3. **Encrypt the database properly**, via the `sqlite3` build hook's SQLCipher
   source, with the key in the platform keystore and a migration path for an
   existing plaintext database — and a test that opens the file raw and
   confirms the text is not readable, because unverified encryption is just a
   claim.
4. **A richer media experience**: real video thumbnails generated off the UI
   isolate, an in-app video player, and pinch-zoom with a shared-element
   transition from the attachment card.
5. **Export options**: a date range, a field picker, and an append-to-existing
   mode. The exact five columns the assignment specifies are hard-coded today,
   which is right for the brief but limiting in practice.
6. **Accessibility pass.** Semantics labels are on the important controls and
   live regions are on the validation meters and status text, but I have not
   driven the app with TalkBack or VoiceOver, and dark-mode contrast is
   theorised from the tokens rather than measured against WCAG AA.
7. **Soft delete with an undo window** instead of an immediate permanent
   delete. Right now a confirmed delete is final — correct for a privacy tool,
   but one mis-tap loses a report.
8. **An optional sync backend**, strictly opt-in and end-to-end encrypted, for
   owners collecting on several devices. Deliberately out of scope here: the
   assignment calls for a local system, and adding a server would mean
   uploading other people's personal data to one.

---

## Honest status

* **Complete and verified by automated tests:** the five-screen flow, BLoC
  wiring, SQLite schema with foreign keys and cascade deletes, the dedicated
  database service, dependency injection, authorisation guards, CSV generation
  (exact headers, escaping, formula-injection neutralisation), file validation
  by magic bytes, the dual-tier storage ordering, and the Thank You
  auto-redirect.
* **Implemented, unverified on hardware:** Google Sign-In, the biometric gate,
  and MediaStore writes to `Download`. The code paths exist and are unit-tested
  with the platform mocked; the platform side itself has not been run on a
  device.
* **Not implemented:** database encryption at rest (reasons above), and widget
  tests for Screens 1–4, History and Settings.

No penetration testing has been carried out, and nothing here should be read as
a claim that the app is free of vulnerabilities.
