import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/errors/failures.dart';
import '../../core/services/app_logger.dart';
import '../../core/utils/result.dart';
import '../../domain/entities/feedback_entry.dart';
import 'csv_builder.dart';
import 'public_storage_service.dart';

/// Where an export ended up, and what went into it.
class ExportOutcome {
  const ExportOutcome({
    required this.fileName,
    required this.privatePath,
    required this.recordCount,
    this.publicDisplayPath,
    this.publicUri,
    this.publicWarning,
  });

  final String fileName;

  /// App-private copy, used for sharing. Always present on success.
  final String privatePath;

  final int recordCount;

  /// Human readable public location, null when the public copy failed.
  final String? publicDisplayPath;
  final String? publicUri;

  /// Set when the file was exported but the public copy could not be written.
  final String? publicWarning;

  bool get hasPublicCopy => publicUri != null;
}

/// Generates the CSV, keeps a private copy and writes the user-visible copy
/// into the public `Download` folder.
///
/// This service does not check authentication: that gate lives in
/// `ExportFeedbackUseCase`, so the biometric prompt cannot be skipped by
/// calling a lower layer.
class CsvExportService {
  CsvExportService({
    required AppLogger logger,
    required PublicStorageService publicStorage,
    Future<Directory> Function()? supportDirectory,
  }) : _logger = logger,
       _publicStorage = publicStorage,
       _supportDirectory = supportDirectory ?? getApplicationSupportDirectory;

  final AppLogger _logger;
  final PublicStorageService _publicStorage;
  final Future<Directory> Function() _supportDirectory;

  static const String _exportFolder = 'exports';

  /// Builds a unique, timestamped name. Nothing is ever overwritten, so an
  /// earlier export cannot be destroyed by a later one.
  static String fileNameFor(DateTime now) {
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(now);
    return 'feedback_export_$stamp.csv';
  }

  Future<Result<ExportOutcome>> export({
    required List<FeedbackEntry> entries,
    required DateTime now,
  }) async {
    try {
      // Rendering is linear in the number of reports and in description
      // length, so anything beyond a handful of rows is moved off the UI
      // isolate to keep the export animation smooth.
      final csv = entries.length > 25
          ? await compute(CsvBuilder.build, entries)
          : CsvBuilder.build(entries);

      final support = await _supportDirectory();
      final directory = Directory(p.join(support.path, _exportFolder));
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }

      final fileName = fileNameFor(now);
      final privatePath = p.join(directory.path, fileName);
      // Written as UTF-8 by default; the BOM is part of the string itself.
      await File(privatePath).writeAsString(csv, flush: true);

      final publicResult = await _publicStorage.savePublicCopy(
        sourcePath: privatePath,
        fileName: fileName,
        folder: PublicFolder.exports,
      );

      return publicResult.fold(
        (location) => Result.success(
          ExportOutcome(
            fileName: location.fileName,
            privatePath: privatePath,
            recordCount: entries.length,
            publicDisplayPath: location.displayPath,
            publicUri: location.uri,
          ),
        ),
        (failure) {
          _logger.warning('Export saved privately only: ${failure.message}');
          return Result.success(
            ExportOutcome(
              fileName: fileName,
              privatePath: privatePath,
              recordCount: entries.length,
              publicWarning: failure.message,
            ),
          );
        },
      );
    } on FileSystemException catch (error, stackTrace) {
      _logger.error(
        'Writing the CSV export failed',
        error: error.osError,
        stackTrace: stackTrace,
      );
      return const Result.failure(
        ExportFailure(
          'The export file could not be written. Check that there is free '
          'space and try again.',
        ),
      );
    } on Object catch (error, stackTrace) {
      _logger.error(
        'CSV generation failed',
        error: error,
        stackTrace: stackTrace,
      );
      return const Result.failure(
        ExportFailure('The export could not be generated. Please try again.'),
      );
    }
  }

  /// Opens the system share sheet for a finished export.
  ///
  /// The private copy is shared rather than the public one, so sharing works
  /// even if the owner has already deleted the file from `Download`.
  Future<Result<void>> share(ExportOutcome outcome) async {
    try {
      final file = File(outcome.privatePath);
      if (!await file.exists()) {
        return const Result.failure(
          ExportFailure('That export file is no longer available.'),
        );
      }
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(outcome.privatePath, mimeType: 'text/csv')],
          fileNameOverrides: [outcome.fileName],
          subject: 'Collected feedback export',
          text:
              'Feedback export with ${outcome.recordCount} '
              'report${outcome.recordCount == 1 ? '' : 's'}.',
        ),
      );
      return const Result.success(null);
    } on Object catch (error, stackTrace) {
      _logger.error(
        'Sharing the export failed',
        error: error,
        stackTrace: stackTrace,
      );
      return const Result.failure(
        ExportFailure('The file could not be shared.'),
      );
    }
  }

  /// Deletes private export copies older than [keep] most recent files, so
  /// generated CSVs do not accumulate inside the app forever.
  Future<void> pruneLocalExports({int keep = 5}) async {
    try {
      final support = await _supportDirectory();
      final directory = Directory(p.join(support.path, _exportFolder));
      if (!await directory.exists()) return;
      final files =
          (await directory.list(followLinks: false).toList())
              .whereType<File>()
              .toList()
            ..sort((a, b) => b.path.compareTo(a.path));
      for (final file in files.skip(keep)) {
        await file.delete();
      }
    } on Object catch (error) {
      _logger.warning('Pruning old exports failed: $error');
    }
  }
}
