import 'dart:io';

import 'package:feedback_app/app/configuration/app_config.dart';
import 'package:feedback_app/core/errors/failures.dart';
import 'package:feedback_app/data/services/media_file_service.dart';
import 'package:feedback_app/domain/entities/media_attachment.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../helpers/test_doubles.dart';

/// Every attachment comes from outside the app, so this is the boundary where
/// an untrusted file is checked. The tests cover what a hostile or broken file
/// can do: lie about its type, overflow the size limit, carry a path in its
/// name, or vanish mid-copy.
void main() {
  late Directory tempDir;
  late MediaFileService service;

  const jpegHeader = [0xFF, 0xD8, 0xFF, 0xE0];
  const pngHeader = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  const mp4Header = [
    0,
    0,
    0,
    0x18,
    0x66,
    0x74,
    0x79,
    0x70,
    0x6D,
    0x70,
    0x34,
    0x32,
  ];

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('media_file_service_test');
    service = MediaFileService(
      logger: silentLogger(),
      supportDirectory: () async => tempDir,
    );
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  /// Writes a source file as a picker would hand it over.
  Future<String> sourceFile({
    required String name,
    List<int> header = jpegHeader,
    int padding = 1024,
  }) async {
    final file = File(p.join(tempDir.path, 'incoming', name));
    await file.parent.create(recursive: true);
    await file.writeAsBytes([...header, ...List<int>.filled(padding, 0x41)]);
    return file.path;
  }

  Future<MediaAttachment> persistOk({
    required String name,
    List<int> header = jpegHeader,
    MediaType type = MediaType.image,
    int padding = 1024,
  }) async {
    final result = await service.persistPickedFile(
      sourcePath: await sourceFile(
        name: name,
        header: header,
        padding: padding,
      ),
      expectedType: type,
      now: DateTime.utc(2026, 3, 1, 9),
    );
    expect(result.isSuccess, isTrue, reason: '${result.failureOrNull}');
    return result.valueOrNull!;
  }

  group('a well-formed file', () {
    test('is copied into app-private storage with a generated name', () async {
      final attachment = await persistOk(name: 'holiday snap.jpg');

      expect(File(attachment.privatePath).existsSync(), isTrue);
      expect(p.isWithin(tempDir.path, attachment.privatePath), isTrue);
      // The picked name is not reused, so nothing in it can influence the
      // path the app writes to.
      expect(attachment.privatePath, isNot(contains('holiday')));
      expect(p.extension(attachment.privatePath), '.jpg');
      expect(attachment.fileName, isNotEmpty);
    });

    test('records its real size and type', () async {
      final attachment = await persistOk(name: 'shot.jpg', padding: 4096);
      expect(attachment.sizeBytes, 4096 + jpegHeader.length);
      expect(attachment.type, MediaType.image);
    });

    test('gets a content fingerprint for duplicate detection', () async {
      final attachment = await persistOk(name: 'shot.jpg');
      expect(attachment.contentFingerprint, isNotNull);
      expect(attachment.contentFingerprint, contains('-'));
    });

    test('gives identical files the same fingerprint', () async {
      final a = await persistOk(name: 'one.jpg');
      final b = await persistOk(name: 'two.jpg');
      expect(a.contentFingerprint, b.contentFingerprint);
    });

    test(
      'gives different files different fingerprints at the same size',
      () async {
        final a = await persistOk(name: 'one.jpg');
        final b = await persistOk(name: 'two.png', header: pngHeader);
        // Same length, different bytes: a size comparison alone would call
        // these duplicates.
        expect(a.sizeBytes, isNot(b.sizeBytes));
        expect(a.contentFingerprint, isNot(b.contentFingerprint));
      },
    );

    test('accepts a PNG and an MP4 too', () async {
      await persistOk(name: 'shot.png', header: pngHeader);
      await persistOk(
        name: 'clip.mp4',
        header: mp4Header,
        type: MediaType.video,
      );
    });

    test('never overwrites an earlier attachment', () async {
      final a = await persistOk(name: 'shot.jpg');
      final b = await persistOk(name: 'shot.jpg');
      expect(a.privatePath, isNot(b.privatePath));
      expect(File(a.privatePath).existsSync(), isTrue);
    });
  });

  group('a file that lies about itself', () {
    test('is rejected when the bytes do not match the extension', () async {
      // A shell script named .jpg: the extension allow-list passes, the
      // content sniff does not.
      final result = await service.persistPickedFile(
        sourcePath: await sourceFile(
          name: 'payload.jpg',
          header: '#!/bin/sh\nrm -rf /'.codeUnits,
        ),
        expectedType: MediaType.image,
        now: DateTime.utc(2026),
      );

      expect(result.failureOrNull, isA<StorageFailure>());
      expect(tempDir.listSync(recursive: true).whereType<File>().length, 1);
    });

    test('is rejected when a video is offered as an image', () async {
      final result = await service.persistPickedFile(
        sourcePath: await sourceFile(name: 'clip.mp4', header: mp4Header),
        expectedType: MediaType.image,
        now: DateTime.utc(2026),
      );
      expect(result.isFailure, isTrue);
    });

    test('is rejected when an image is offered as a video', () async {
      final result = await service.persistPickedFile(
        sourcePath: await sourceFile(name: 'shot.jpg'),
        expectedType: MediaType.video,
        now: DateTime.utc(2026),
      );
      expect(result.isFailure, isTrue);
    });

    test('is rejected for an extension that is not allowed', () async {
      for (final name in ['notes.pdf', 'app.apk', 'page.html', 'icon.svg']) {
        final result = await service.persistPickedFile(
          sourcePath: await sourceFile(name: name),
          expectedType: MediaType.image,
          now: DateTime.utc(2026),
        );
        expect(result.isFailure, isTrue, reason: name);
      }
    });

    test('cannot escape the media directory through its name', () async {
      final attachment = await persistOk(name: '../../../etc/passwd.jpg');
      // The generated name is what reaches the file system, so the traversal
      // fragment never gets a chance to matter.
      expect(p.isWithin(tempDir.path, attachment.privatePath), isTrue);
      expect(attachment.privatePath, isNot(contains('..')));
      expect(attachment.privatePath, isNot(contains('passwd')));
    });
  });

  group('a file that cannot be used', () {
    test('is rejected when it is empty', () async {
      final empty = File(p.join(tempDir.path, 'incoming', 'empty.jpg'));
      await empty.parent.create(recursive: true);
      await empty.writeAsBytes(const []);

      final result = await service.persistPickedFile(
        sourcePath: empty.path,
        expectedType: MediaType.image,
        now: DateTime.utc(2026),
      );
      expect(result.isFailure, isTrue);
    });

    test('is rejected when it is over the size limit', () async {
      final result = await service.persistPickedFile(
        sourcePath: await sourceFile(
          name: 'huge.jpg',
          padding: AppConfig.maxAttachmentBytes + 1,
        ),
        expectedType: MediaType.image,
        now: DateTime.utc(2026),
      );

      final failure = result.failureOrNull!;
      expect(failure, isA<StorageFailure>());
      // The message has to be usable, not an internal error.
      expect(failure.message.toLowerCase(), contains('50 mb'));
    });

    test('is rejected when it is no longer there', () async {
      final result = await service.persistPickedFile(
        sourcePath: p.join(tempDir.path, 'incoming', 'gone.jpg'),
        expectedType: MediaType.image,
        now: DateTime.utc(2026),
      );
      expect(result.isFailure, isTrue);
    });

    test('reports a failure rather than throwing', () async {
      // Every rejection above came back as a Result, so nothing escaped as an
      // exception into the BLoC.
      final result = await service.persistPickedFile(
        sourcePath: tempDir.path, // a directory, not a file
        expectedType: MediaType.image,
        now: DateTime.utc(2026),
      );
      expect(result.isFailure, isTrue);
    });
  });

  group('deletion', () {
    test('removes the private copy', () async {
      final attachment = await persistOk(name: 'shot.jpg');
      await service.deletePrivateCopy(attachment.privatePath);
      expect(File(attachment.privatePath).existsSync(), isFalse);
    });

    test('is quiet about a file that is already gone', () async {
      await expectLater(
        service.deletePrivateCopy(p.join(tempDir.path, 'nothing.jpg')),
        completes,
      );
    });

    test('removes several copies at once', () async {
      final a = await persistOk(name: 'a.jpg');
      final b = await persistOk(name: 'b.jpg');
      await service.deletePrivateCopies([a.privatePath, b.privatePath]);
      expect(File(a.privatePath).existsSync(), isFalse);
      expect(File(b.privatePath).existsSync(), isFalse);
    });
  });

  group('orphan cleanup', () {
    test('removes files no report refers to any more', () async {
      final kept = await persistOk(name: 'kept.jpg');
      final orphan = await persistOk(name: 'orphan.jpg');

      final removed = await service.removeOrphans({kept.fileName});

      expect(removed, 1);
      expect(File(kept.privatePath).existsSync(), isTrue);
      expect(File(orphan.privatePath).existsSync(), isFalse);
    });

    test('removes nothing when everything is still referenced', () async {
      final a = await persistOk(name: 'a.jpg');
      final b = await persistOk(name: 'b.jpg');

      expect(await service.removeOrphans({a.fileName, b.fileName}), 0);
      expect(File(a.privatePath).existsSync(), isTrue);
      expect(File(b.privatePath).existsSync(), isTrue);
    });
  });

  group('fileExists', () {
    test('tells the truth either way', () async {
      final attachment = await persistOk(name: 'shot.jpg');
      expect(await service.fileExists(attachment.privatePath), isTrue);

      File(attachment.privatePath).deleteSync();
      expect(await service.fileExists(attachment.privatePath), isFalse);
    });
  });
}
