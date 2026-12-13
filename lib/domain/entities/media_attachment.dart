import 'package:equatable/equatable.dart';

enum MediaType {
  image,
  video;

  String get label => switch (this) {
    MediaType.image => 'Image',
    MediaType.video => 'Video',
  };
}

/// A media file attached to a report.
///
/// Two locations are tracked on purpose:
///
/// * [privatePath] is the app-private copy and the source of truth. It lives
///   inside the application support directory and is not reachable by other
///   apps.
/// * [publicUri] / [publicFileName] describe the copy written into the public
///   `Download/FeedbackCollector/Media` folder, which the assignment requires.
///   It is nullable because the public write can legitimately fail (permission
///   denied, no space) without the attachment being lost.
class MediaAttachment extends Equatable {
  const MediaAttachment({
    required this.id,
    required this.privatePath,
    required this.fileName,
    required this.type,
    required this.sizeBytes,
    required this.createdAt,
    this.publicUri,
    this.publicFileName,
    this.contentFingerprint,
  });

  final String id;
  final String privatePath;
  final String fileName;
  final MediaType type;
  final int sizeBytes;
  final DateTime createdAt;
  final String? publicUri;
  final String? publicFileName;

  /// Cheap content digest of the private copy, used only to spot the same file
  /// being attached twice while a draft is being filled in. It is not stored
  /// in the database and is not a security control — a non-cryptographic hash
  /// is enough to tell two user-picked files apart.
  final String? contentFingerprint;

  bool get hasPublicCopy => publicUri != null;

  /// Reference printed in the CSV. Prefers the public location, because that
  /// is the one the reader of the CSV can actually open.
  String get csvReference {
    if (publicUri != null) {
      final name = publicFileName ?? fileName;
      return '${type.label}: $name ($publicUri)';
    }
    return '${type.label}: $fileName (app-private copy only)';
  }

  String get readableSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  MediaAttachment copyWith({String? publicUri, String? publicFileName}) {
    return MediaAttachment(
      id: id,
      privatePath: privatePath,
      fileName: fileName,
      type: type,
      sizeBytes: sizeBytes,
      createdAt: createdAt,
      publicUri: publicUri ?? this.publicUri,
      publicFileName: publicFileName ?? this.publicFileName,
      contentFingerprint: contentFingerprint,
    );
  }

  @override
  List<Object?> get props => [
    id,
    privatePath,
    fileName,
    type,
    sizeBytes,
    createdAt,
    publicUri,
    publicFileName,
  ];
}
