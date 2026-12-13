/// Compile-time application configuration.
///
/// Values are supplied with `--dart-define` so that no environment specific
/// identifier is committed to the repository. See README.md for the exact
/// commands.
class AppConfig {
  const AppConfig._();

  /// OAuth 2.0 *web* client id from the Firebase project.
  ///
  /// On Android, `google_sign_in` 7.x uses Credential Manager, which only
  /// returns a Google ID token when a server client id is supplied. Without it
  /// Firebase cannot be given a credential, so the app reports a configuration
  /// error instead of silently failing.
  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );

  /// iOS/macOS OAuth client id. Optional: when omitted the value from
  /// `GoogleService-Info.plist` is used.
  static const String googleIosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
  );

  static bool get hasGoogleServerClientId => googleServerClientId.isNotEmpty;

  /// Folder created inside the public `Download` directory.
  static const String publicFolderName = 'FeedbackCollector';

  /// Sub-folder for media copies, relative to [publicFolderName].
  static const String publicMediaFolder = 'Media';

  /// Sub-folder for CSV exports, relative to [publicFolderName].
  static const String publicExportFolder = 'Exports';

  static const String databaseName = 'feedback_collector';

  /// Maximum accepted size for a single attachment.
  static const int maxAttachmentBytes = 50 * 1024 * 1024;

  /// Maximum number of attachments per report.
  static const int maxAttachmentsPerReport = 10;

  static const int minDescriptionLength = 20;
  static const int maxDescriptionLength = 2000;

  /// How long the Thank You screen stays before returning to User Details.
  static const Duration thankYouRedirectDelay = Duration(seconds: 4);
}
