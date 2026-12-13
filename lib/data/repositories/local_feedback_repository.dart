import 'package:path/path.dart' as p;

import '../../core/errors/failures.dart';
import '../../core/helpers/validators.dart';
import '../../core/services/app_logger.dart';
import '../../core/utils/result.dart';
import '../../domain/entities/device_snapshot.dart';
import '../../domain/entities/feedback_entry.dart';
import '../../domain/entities/media_attachment.dart';
import '../../domain/entities/submission_outcome.dart';
import '../../domain/entities/submitter_details.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/repositories/feedback_repository.dart';
import '../database/app_database.dart';
import '../database/database_service.dart';
import '../models/feedback_record.dart';
import '../services/media_file_service.dart';
import '../services/public_storage_service.dart';

/// Local-only feedback storage.
///
/// Reaches the database exclusively through [DatabaseService] and the file
/// system exclusively through [MediaFileService] / [PublicStorageService].
///
/// Authorisation is enforced here rather than only in the router: every
/// operation that reads, writes or deletes collected feedback first checks
/// that a device owner is signed in. A navigation guard can be bypassed by a
/// deep link or a stale widget; this check cannot.
class LocalFeedbackRepository implements FeedbackRepository {
  LocalFeedbackRepository({
    required DatabaseService databaseService,
    required MediaFileService mediaFileService,
    required PublicStorageService publicStorageService,
    required AuthRepository authRepository,
    required AppLogger logger,
    DateTime Function()? clock,
  }) : _db = databaseService,
       _media = mediaFileService,
       _publicStorage = publicStorageService,
       _auth = authRepository,
       _logger = logger,
       _now = clock ?? DateTime.now;

  final DatabaseService _db;
  final MediaFileService _media;
  final PublicStorageService _publicStorage;
  final AuthRepository _auth;
  final AppLogger _logger;
  final DateTime Function() _now;

  @override
  Future<Result<SubmissionOutcome>> submit({
    required String reportId,
    required SubmitterDetails submitter,
    required String description,
    required DeviceSnapshot device,
    required List<MediaAttachment> attachments,
  }) async {
    final ownerResult = await _auth.requireFreshOwner();
    if (ownerResult.isFailure) {
      return Result.failure(ownerResult.failureOrNull!);
    }
    final owner = ownerResult.valueOrNull!;

    final trimmedSubmitter = submitter.trimmed();
    final trimmedDescription = description.trim();

    // The same validators the screens use, applied again at the edge of the
    // database. A draft assembled by any other path — a deep link, a stale
    // widget, a future caller — still cannot store a malformed report.
    final problem =
        Validators.name(trimmedSubmitter.name) ??
        Validators.email(trimmedSubmitter.email) ??
        Validators.contactNumber(trimmedSubmitter.contact) ??
        Validators.description(trimmedDescription);
    if (problem != null) {
      return Result.failure(ValidationFailure(problem));
    }

    try {
      // Makes a double tap harmless: the second attempt finds the report and
      // returns it instead of writing a second copy.
      if (await _db.reportExists(reportId)) {
        final existing = await _db.findFeedbackEntry(reportId);
        if (existing != null) {
          _logger.info('Ignored a duplicate submission for an existing id.');
          return Result.success(SubmissionOutcome(entry: _toEntry(existing)));
        }
      }

      final createdAt = _now();
      final userId = _deriveUserId(reportId);

      await _db.createFeedbackEntry(
        user: FeedbackUserRow(
          id: userId,
          name: trimmedSubmitter.name,
          email: trimmedSubmitter.email,
          contact: trimmedSubmitter.contact,
          createdAt: createdAt,
        ),
        report: BugReportRow(
          id: reportId,
          userId: userId,
          description: trimmedDescription,
          deviceManufacturer: device.manufacturer,
          deviceModel: device.model,
          operatingSystem: device.operatingSystem,
          osVersion: device.osVersion,
          appVersion: device.appVersion,
          ownerEmail: owner.email,
          ownerName: owner.displayName,
          createdAt: createdAt,
        ),
        attachments: [
          for (final attachment in attachments)
            MediaAttachmentRow(
              id: attachment.id,
              bugReportId: reportId,
              filePath: attachment.privatePath,
              fileName: attachment.fileName,
              mediaType: attachment.type,
              fileSize: attachment.sizeBytes,
              createdAt: attachment.createdAt,
            ),
        ],
      );

      // Only now that the report is safely stored are public copies written.
      // Doing it in this order means a failed transaction can never leave a
      // file in the user's Downloads folder for a report that does not exist.
      final publicResult = await _writePublicCopies(
        reportId: reportId,
        attachments: attachments,
      );

      final stored = await _db.findFeedbackEntry(reportId);
      final entry = stored != null
          ? _toEntry(stored)
          : FeedbackEntry(
              id: reportId,
              submitter: trimmedSubmitter,
              description: trimmedDescription,
              device: device,
              ownerEmail: owner.email,
              ownerName: owner.displayName,
              createdAt: createdAt,
              attachments: attachments,
            );

      return Result.success(
        SubmissionOutcome(
          entry: entry,
          publicCopyWarning: publicResult.warning,
          publicDisplayPath: publicResult.displayPath,
        ),
      );
    } on Object catch (error, stackTrace) {
      _logger.error(
        'Saving a report failed',
        error: error,
        stackTrace: stackTrace,
      );
      return const Result.failure(
        DatabaseFailure(
          'The report could not be saved. Nothing was stored, so you can try '
          'again.',
        ),
      );
    }
  }

  @override
  Future<Result<List<FeedbackEntry>>> history({
    String? search,
    FeedbackSort sort = FeedbackSort.newestFirst,
    FeedbackFilter filter = FeedbackFilter.all,
  }) async {
    final guard = _requireOwner();
    if (guard != null) return Result.failure(guard);
    try {
      final records = await _db.queryFeedbackEntries(
        search: search,
        sort: sort,
        filter: filter,
      );
      return Result.success(records.map(_toEntry).toList());
    } on Object catch (error, stackTrace) {
      _logger.error(
        'Reading the report history failed',
        error: error,
        stackTrace: stackTrace,
      );
      return const Result.failure(
        DatabaseFailure('Saved reports could not be loaded.'),
      );
    }
  }

  @override
  Future<Result<FeedbackEntry?>> findById(String reportId) async {
    final guard = _requireOwner();
    if (guard != null) return Result.failure(guard);
    try {
      final record = await _db.findFeedbackEntry(reportId);
      return Result.success(record == null ? null : _toEntry(record));
    } on Object catch (error, stackTrace) {
      _logger.error(
        'Reading a report failed',
        error: error,
        stackTrace: stackTrace,
      );
      return const Result.failure(
        DatabaseFailure('That report could not be loaded.'),
      );
    }
  }

  @override
  Future<Result<void>> delete(String reportId) async {
    final guard = _requireOwner();
    if (guard != null) return Result.failure(guard);
    try {
      final deleted = await _db.deleteFeedbackEntry(reportId);
      if (deleted == null) {
        // Already gone: that is the requested end state.
        return const Result.success(null);
      }

      // Rows first, then files. If the app dies between the two, the files
      // are unreferenced and `cleanUpOrphanedMedia` removes them on the next
      // run; the reverse order would leave rows pointing at missing files.
      for (final row in deleted.attachments) {
        await _media.deletePrivateCopy(row.filePath);
        final publicName = row.publicFileName;
        if (publicName != null) {
          await _publicStorage.deletePublicCopy(
            fileName: publicName,
            folder: PublicFolder.media,
          );
        }
      }
      return const Result.success(null);
    } on Object catch (error, stackTrace) {
      _logger.error(
        'Deleting a report failed',
        error: error,
        stackTrace: stackTrace,
      );
      return const Result.failure(
        DatabaseFailure('That report could not be deleted.'),
      );
    }
  }

  @override
  Future<Result<List<FeedbackEntry>>> allForExport() async {
    final guard = _requireOwner();
    if (guard != null) return Result.failure(guard);
    try {
      final records = await _db.allFeedbackEntriesForExport();
      return Result.success(records.map(_toEntry).toList());
    } on Object catch (error, stackTrace) {
      _logger.error(
        'Reading reports for export failed',
        error: error,
        stackTrace: stackTrace,
      );
      return const Result.failure(
        DatabaseFailure('Saved reports could not be read for export.'),
      );
    }
  }

  @override
  Future<Result<int>> count() async {
    final guard = _requireOwner();
    if (guard != null) return Result.failure(guard);
    try {
      return Result.success(await _db.countFeedbackEntries());
    } on Object catch (error) {
      _logger.warning('Counting reports failed: $error');
      return const Result.failure(
        DatabaseFailure('Saved reports could not be counted.'),
      );
    }
  }

  @override
  Future<Result<int>> removeAllPublicCopies() async {
    final guard = _requireOwner();
    if (guard != null) return Result.failure(guard);
    try {
      final rows = await _db.attachmentsWithPublicCopies();
      var removed = 0;
      for (final row in rows) {
        final name = row.publicFileName;
        if (name != null) {
          await _publicStorage.deletePublicCopy(
            fileName: name,
            folder: PublicFolder.media,
          );
        }
        await _db.setAttachmentPublicLocation(
          attachmentId: row.id,
          publicUri: null,
          publicFileName: null,
        );
        removed++;
      }
      return Result.success(removed);
    } on Object catch (error, stackTrace) {
      _logger.error(
        'Removing public copies failed',
        error: error,
        stackTrace: stackTrace,
      );
      return const Result.failure(
        StorageFailure('Public copies could not be removed.'),
      );
    }
  }

  @override
  Future<Result<int>> cleanUpOrphanedMedia() async {
    final guard = _requireOwner();
    if (guard != null) return Result.failure(guard);
    try {
      final records = await _db.queryFeedbackEntries();
      final known = <String>{
        for (final record in records)
          for (final attachment in record.attachments) attachment.fileName,
      };
      return Result.success(await _media.removeOrphans(known));
    } on Object catch (error) {
      _logger.warning('Orphan cleanup failed: $error');
      return const Result.failure(
        StorageFailure('Unused media files could not be cleaned up.'),
      );
    }
  }

  Failure? _requireOwner() {
    if (_auth.currentOwner == null) return const UnauthorizedFailure();
    return null;
  }

  /// Copies each attachment into the public `Download` folder and records
  /// where it landed.
  ///
  /// Public names are derived from the report id and the attachment position,
  /// never from the submitter's name: these files are visible to other apps
  /// and to anyone browsing the device, so the file name must not leak who
  /// reported what.
  Future<_PublicCopyOutcome> _writePublicCopies({
    required String reportId,
    required List<MediaAttachment> attachments,
  }) async {
    if (attachments.isEmpty) return const _PublicCopyOutcome();

    final shortId = reportId.length >= 8 ? reportId.substring(0, 8) : reportId;
    var failures = 0;
    String? displayPath;
    String? firstFailure;

    for (var i = 0; i < attachments.length; i++) {
      final attachment = attachments[i];
      final extension = p.extension(attachment.fileName);
      final publicName = 'feedback_${shortId}_${i + 1}$extension';

      final result = await _publicStorage.savePublicCopy(
        sourcePath: attachment.privatePath,
        fileName: publicName,
        folder: PublicFolder.media,
      );

      await result.fold(
        (location) async {
          displayPath ??= location.displayPath;
          await _db.setAttachmentPublicLocation(
            attachmentId: attachment.id,
            publicUri: location.uri,
            publicFileName: location.fileName,
          );
        },
        (failure) async {
          failures++;
          firstFailure ??= failure.message;
        },
      );
    }

    if (failures == 0) {
      return _PublicCopyOutcome(displayPath: displayPath);
    }
    return _PublicCopyOutcome(
      displayPath: displayPath,
      warning: failures == attachments.length
          ? firstFailure
          : '$failures of ${attachments.length} attachments could not be '
                'copied to Downloads. All of them are stored inside the app.',
    );
  }

  /// Each report keeps its own submitter row, so the contact details recorded
  /// alongside a report are exactly the ones given at that moment. The id is
  /// derived from the report id to stay deterministic across a retry.
  static String _deriveUserId(String reportId) {
    const suffix = '-u';
    if (reportId.length + suffix.length <= 36) return reportId + suffix;
    return reportId.substring(0, 36 - suffix.length) + suffix;
  }

  FeedbackEntry _toEntry(FeedbackRecord record) {
    return FeedbackEntry(
      id: record.report.id,
      submitter: SubmitterDetails(
        name: record.user.name,
        email: record.user.email,
        contact: record.user.contact,
      ),
      description: record.report.description,
      device: DeviceSnapshot(
        manufacturer: record.report.deviceManufacturer,
        model: record.report.deviceModel,
        operatingSystem: record.report.operatingSystem,
        osVersion: record.report.osVersion,
        appVersion: record.report.appVersion,
      ),
      ownerEmail: record.report.ownerEmail,
      ownerName: record.report.ownerName,
      createdAt: record.report.createdAt,
      attachments: [
        for (final row in record.attachments)
          MediaAttachment(
            id: row.id,
            privatePath: row.filePath,
            fileName: row.fileName,
            type: row.mediaType,
            sizeBytes: row.fileSize,
            createdAt: row.createdAt,
            publicUri: row.publicUri,
            publicFileName: row.publicFileName,
          ),
      ],
    );
  }
}

class _PublicCopyOutcome {
  const _PublicCopyOutcome({this.warning, this.displayPath});

  final String? warning;
  final String? displayPath;
}
