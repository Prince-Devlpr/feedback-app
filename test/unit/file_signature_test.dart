import 'dart:typed_data';

import 'package:feedback_app/data/services/file_signature.dart';
import 'package:feedback_app/domain/entities/media_attachment.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds a probe buffer with [prefix] at the start, padded to the length the
/// service actually reads.
Uint8List probe(List<int> prefix) {
  final bytes = Uint8List(FileSignature.probeLength);
  for (var i = 0; i < prefix.length && i < bytes.length; i++) {
    bytes[i] = prefix[i];
  }
  return bytes;
}

List<int> ascii(String text) => text.codeUnits;

void main() {
  group('detect', () {
    test('recognises JPEG', () {
      expect(detectOf([0xFF, 0xD8, 0xFF, 0xE0]), MediaType.image);
    });

    test('recognises PNG', () {
      expect(
        detectOf([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
        MediaType.image,
      );
    });

    test('recognises GIF', () {
      expect(detectOf(ascii('GIF89a')), MediaType.image);
    });

    test('recognises BMP', () {
      expect(detectOf(ascii('BM')), MediaType.image);
    });

    test('recognises WEBP inside a RIFF container', () {
      expect(
        detectOf([...ascii('RIFF'), 0, 0, 0, 0, ...ascii('WEBP')]),
        MediaType.image,
      );
    });

    test('recognises AVI inside a RIFF container as a video', () {
      expect(
        detectOf([...ascii('RIFF'), 0, 0, 0, 0, ...ascii('AVI ')]),
        MediaType.video,
      );
    });

    test('recognises Matroska / WebM', () {
      expect(detectOf([0x1A, 0x45, 0xDF, 0xA3]), MediaType.video);
    });

    test('reads an ISO-BMFF brand to tell MP4 from HEIC', () {
      expect(
        detectOf([0, 0, 0, 0x18, ...ascii('ftyp'), ...ascii('mp42')]),
        MediaType.video,
      );
      expect(
        detectOf([0, 0, 0, 0x18, ...ascii('ftyp'), ...ascii('heic')]),
        MediaType.image,
      );
    });

    test('returns null for something that is not media at all', () {
      expect(detectOf(ascii('%PDF-1.7')), isNull);
      expect(detectOf(ascii('#!/bin/sh\n')), isNull);
      expect(detectOf(ascii('<?xml version="1.0"?>')), isNull);
      expect(detectOf([0x4D, 0x5A]), isNull); // Windows executable
    });

    test('returns null for an empty buffer rather than throwing', () {
      expect(FileSignature.detect(Uint8List(0)), isNull);
    });

    test('is not fooled by a .jpg name on a shell script', () {
      // The point of sniffing: the extension says image, the bytes do not.
      expect(FileSignature.normalisedExtension('payload.jpg'), 'jpg');
      expect(detectOf(ascii('#!/bin/sh\nrm -rf /')), isNull);
    });
  });

  group('normalisedExtension', () {
    test('lower-cases and keeps only the final segment', () {
      expect(FileSignature.normalisedExtension('Photo.JPG'), 'jpg');
      expect(FileSignature.normalisedExtension('a.tar.gz'), 'gz');
    });

    test('strips anything that is not a letter or digit', () {
      expect(FileSignature.normalisedExtension('shot.jpg%00'), 'jpg00');
      expect(FileSignature.normalisedExtension('shot.jp g'), 'jpg');
    });

    test('cannot carry a path separator out of the extension', () {
      // A crafted name must not let a directory fragment through.
      expect(
        FileSignature.normalisedExtension('shot.jpg/../../etc/passwd'),
        isNot(contains('/')),
      );
      expect(
        FileSignature.normalisedExtension(r'shot.jpg\..\..\windows'),
        isNot(contains(r'\')),
      );
    });

    test('is empty when there is no extension', () {
      expect(FileSignature.normalisedExtension('screenshot'), '');
      expect(FileSignature.normalisedExtension(''), '');
    });

    test('is capped in length, so a long tail cannot be smuggled in', () {
      expect(
        FileSignature.normalisedExtension('shot.${'a' * 200}').length,
        lessThanOrEqualTo(5),
      );
    });
  });

  group('isAllowedExtension', () {
    test('accepts the expected image extensions', () {
      for (final ext in ['jpg', 'jpeg', 'png', 'webp']) {
        expect(
          FileSignature.isAllowedExtension(ext, MediaType.image),
          isTrue,
          reason: ext,
        );
      }
    });

    test('accepts the expected video extensions', () {
      for (final ext in ['mp4', 'mov']) {
        expect(
          FileSignature.isAllowedExtension(ext, MediaType.video),
          isTrue,
          reason: ext,
        );
      }
    });

    test('rejects an executable or archive extension', () {
      for (final ext in ['exe', 'sh', 'apk', 'zip', 'pdf', 'svg', 'html']) {
        expect(
          FileSignature.isAllowedExtension(ext, MediaType.image),
          isFalse,
          reason: ext,
        );
        expect(
          FileSignature.isAllowedExtension(ext, MediaType.video),
          isFalse,
          reason: ext,
        );
      }
    });

    test('does not let a video extension through as an image', () {
      expect(FileSignature.isAllowedExtension('mp4', MediaType.image), isFalse);
      expect(FileSignature.isAllowedExtension('png', MediaType.video), isFalse);
    });
  });
}

MediaType? detectOf(List<int> prefix) => FileSignature.detect(probe(prefix));
