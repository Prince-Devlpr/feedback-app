# Draft submission e-mail

Ready to send once the repository is pushed and the `<...>` placeholders are
filled in. Nothing here has been sent.

---

**To:** info@remoteward.com
**Subject:** Flutter assignment submission — User Feedback & Bug Reporting app — `<Your Name>`

---

Hello,

Please find my submission for the Flutter developer assignment: a User Feedback
and Bug Reporting application.

**Repository:** `<https://github.com/your-username/feedback-collector>`

**Summary**

The app implements the five-screen flow exactly as specified — Google Login →
User Details → Bug Description → Media Collection → Thank You, with the Thank
You screen automatically returning to User Details after a short visible
countdown, with the form cleared, ready for the next entry. Authentication is
Google Sign-In through Firebase, and only the authenticated device owner can
collect, view, delete or export anything; that check is enforced inside the
repository layer rather than only by navigation guards. State is managed by
seven separate BLoCs with `flutter_bloc`, and every control on screen reacts to
BLoC state. Data is persisted in a local SQLite database through Drift, behind
a dedicated `DatabaseService` that is the only class in the codebase touching
the database, with dependency injection via `get_it`. Attachments and the CSV
export are written to the public Downloads folder through MediaStore, and the
CSV uses the exact five columns requested — Device Owner, User Details,
Bug/Issue, User Device, Description and Media Links — with export gated behind
a genuine system fingerprint-or-device-credential prompt via `local_auth`.
Alongside the mandatory flow the app also provides searchable, filterable
feedback history with detail views and deletion, and a Settings screen that
discloses and can undo the one deliberate privacy trade-off described below.

**Setup**

The repository does not include Firebase credentials. To run it you will need
to create a Firebase project, enable the Google sign-in provider, register the
Android app with package name `com.remoteward.feedback_app` **including its
SHA-1 and SHA-256 fingerprints** (Google Sign-In returns no ID token without
them), drop `google-services.json` into `android/app/`, and pass the web OAuth
client id at build time:

```
flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=<your-web-client-id>
```

Without those files the app still builds and runs — the login screen shows a
"Setup required" notice rather than crashing. Full step-by-step instructions,
including the `*.example` config templates, are in the README.

**Documents**

- `DESIGN_DOCUMENT.md` — design choices, challenges faced, and what I would do
  with more time (the brief document requested in the assignment)
- `README.md` — setup, architecture, database design, security measures, known
  limitations, and a traceability table mapping each requirement to its
  implementing files and tests

**One trade-off worth flagging**

The assignment asks for media and the CSV to be saved to the Downloads folder,
which is outside the app's sandbox and therefore readable by other apps. Since
the data is other people's names, contact details and screenshots, I
implemented the requirement in full but kept an app-private copy as the source
of truth, write the public copy only after the database transaction commits,
name public files so they never contain a submitter's name, disclose the
exposure to the owner on first run and in Settings, and provide a one-tap
removal of everything the app wrote to Downloads. The reasoning is in the
design document.

**Honest status**

241 unit and widget tests pass and `flutter analyze` is clean. Google
Sign-In, the biometric prompt and MediaStore writes are implemented against the
real SDKs but have not been run on physical hardware, as I had no device or
emulator available in my build environment — I have marked them as such rather
than claim otherwise. The integration test compiles but has not been executed
for the same reason, widget tests currently cover the Thank You screen only,
and the SQLite database is not encrypted at rest; the README explains why and
what I would do instead. No penetration testing has been performed.

I would be glad to walk through any part of the implementation, and I am happy
to run the hardware-dependent flows on a device if that would help.

Thank you for your time.

Best regards,
`<Your Name>`
`<Your phone number>`
`<Your LinkedIn or portfolio, if you want to include it>`

---

## Before sending — checklist

- [ ] `flutter analyze` clean and `flutter test` green (currently: clean, 241 passing)
- [ ] `git status` clean; no `google-services.json`, `GoogleService-Info.plist`, keystore or `.env` committed
- [ ] Repository pushed and **publicly accessible** (open the link in a private window to confirm)
- [ ] `README.md` and `DESIGN_DOCUMENT.md` render correctly on GitHub
- [ ] Repository link in the e-mail replaced with the real URL
- [ ] Your name, phone number and any links filled in
- [ ] Optional but recommended: screenshots or a short screen recording of the five-screen flow added to the README
- [ ] Optional: verify the three hardware flows on a device first, and update the status paragraph if they pass
