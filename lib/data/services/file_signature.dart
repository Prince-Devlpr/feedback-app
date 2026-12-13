import 'dart:typed_data';

import '../../domain/entities/media_attachment.dart';

/// Content sniffing for picked media.
///
/// File names and the MIME type reported by a picker both come from outside
/// the app and are trivially wrong or hostile, so the first bytes of the file
/// decide what it actually is. A `.jpg` that is really a ZIP is rejected here
/// rather than being copied into app storage and later handed to a decoder.
class FileSignature {
  const FileSignature._();

  static const Set<String> imageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'heic',
    'heif',
    'bmp',
  };

  static const Set<String> videoExtensions = {
    'mp4',
    'mov',
    'm4v',
    '3gp',
    'webm',
    'mkv',
    'avi',
  };

  /// Number of leading bytes needed to recognise every format above.
  static const int probeLength = 32;

  /// The media kind [bytes] really is, or null when unrecognised.
  static MediaType? detect(Uint8List bytes) {
    if (_startsWith(bytes, [0xFF, 0xD8, 0xFF])) return MediaType.image;
    if (_startsWith(bytes, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
      return MediaType.image;
    }
    if (_matchesAscii(bytes, 0, 'GIF8')) return MediaType.image;
    if (_startsWith(bytes, [0x42, 0x4D])) return MediaType.image; // BMP

    if (_matchesAscii(bytes, 0, 'RIFF')) {
      if (_matchesAscii(bytes, 8, 'WEBP')) return MediaType.image;
      if (_matchesAscii(bytes, 8, 'AVI ')) return MediaType.video;
      return null;
    }

    // Matroska / WebM.
    if (_startsWith(bytes, [0x1A, 0x45, 0xDF, 0xA3])) return MediaType.video;

    // ISO base media: the brand at offset 8 says whether it is a still image
    // container (HEIF) or a movie.
    if (_matchesAscii(bytes, 4, 'ftyp')) {
      final brand = _ascii(bytes, 8, 4);
      if (brand == null) return null;
      const imageBrands = {'heic', 'heix', 'hevc', 'mif1', 'msf1', 'avif'};
      const videoBrands = {
        'isom',
        'iso2',
        'iso4',
        'iso5',
        'iso6',
        'mp41',
        'mp42',
        'avc1',
        'qt  ',
        'M4V ',
        '3gp4',
        '3gp5',
        '3gp6',
        '3g2a',
        'hvc1',
        'dash',
      };
      if (imageBrands.contains(brand.toLowerCase())) return MediaType.image;
      if (videoBrands.contains(brand) ||
          videoBrands.contains(brand.toLowerCase())) {
        return MediaType.video;
      }
      // Unknown ISO brand: treat as video, the far more common case, but only
      // because the container itself was recognised.
      return MediaType.video;
    }

    return null;
  }

  /// Lower-case extension without the dot, or an empty string.
  ///
  /// Only the final segment after the last dot is considered and anything that
  /// is not a letter or digit is dropped, so `../../evil.sh` cannot smuggle
  /// path separators into a generated file name.
  static String normalisedExtension(String fileName) {
    final lastDot = fileName.lastIndexOf('.');
    if (lastDot < 0 || lastDot == fileName.length - 1) return '';
    final raw = fileName.substring(lastDot + 1).toLowerCase();
    final cleaned = raw.replaceAll(RegExp(r'[^a-z0-9]'), '');
    return cleaned.length > 5 ? '' : cleaned;
  }

  static bool isAllowedExtension(String extension, MediaType type) {
    return switch (type) {
      MediaType.image => imageExtensions.contains(extension),
      MediaType.video => videoExtensions.contains(extension),
    };
  }

  static bool _startsWith(Uint8List bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }

  static String? _ascii(Uint8List bytes, int offset, int length) {
    if (bytes.length < offset + length) return null;
    return String.fromCharCodes(bytes.sublist(offset, offset + length));
  }

  static bool _matchesAscii(Uint8List bytes, int offset, String expected) {
    return _ascii(bytes, offset, expected.length) == expected;
  }
}
