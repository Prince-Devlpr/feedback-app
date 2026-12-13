import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'app_logger.dart';

/// Small key/value store backed by the Android Keystore and the iOS Keychain.
///
/// Used for the few values that are either personal data or a security
/// decision, and therefore should not sit in SharedPreferences/NSUserDefaults
/// where any backup or rooted-device file read picks them up:
///
/// * the last signed-in owner's identity, shown while Firebase restores the
///   session, and
/// * whether the owner has acknowledged that files written to the public
///   `Download` folder leave the app's protection.
///
/// Reads never throw: a wiped keystore (for example after a restore onto a new
/// device) is treated as "no value", not as a crash.
class SecureStoreService {
  SecureStoreService({FlutterSecureStorage? storage, required AppLogger logger})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            // Keystore-backed on Android by default. On iOS the values are
            // bound to this device and are not synced to iCloud, so a backup
            // restored onto another phone cannot read them.
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
              synchronizable: false,
            ),
          ),
      _logger = logger;

  final FlutterSecureStorage _storage;
  final AppLogger _logger;

  static const String _ownerUidKey = 'owner_uid';
  static const String _ownerEmailKey = 'owner_email';
  static const String _ownerNameKey = 'owner_name';
  static const String _publicStorageNoticeKey = 'public_storage_notice_ack';

  Future<void> cacheOwner({
    required String uid,
    required String email,
    String? displayName,
  }) async {
    await _write(_ownerUidKey, uid);
    await _write(_ownerEmailKey, email);
    await _write(_ownerNameKey, displayName);
  }

  Future<void> clearOwner() async {
    await _delete(_ownerUidKey);
    await _delete(_ownerEmailKey);
    await _delete(_ownerNameKey);
  }

  Future<CachedOwner?> cachedOwner() async {
    final uid = await _read(_ownerUidKey);
    final email = await _read(_ownerEmailKey);
    if (uid == null || email == null) return null;
    return CachedOwner(
      uid: uid,
      email: email,
      displayName: await _read(_ownerNameKey),
    );
  }

  Future<bool> hasAcknowledgedPublicStorageNotice() async {
    return (await _read(_publicStorageNoticeKey)) == 'true';
  }

  Future<void> acknowledgePublicStorageNotice() {
    return _write(_publicStorageNoticeKey, 'true');
  }

  /// Re-arms the disclosure, so it is shown again the next time public copies
  /// start being written. Called after the owner removes the public copies.
  Future<void> resetPublicStorageNotice() {
    return _delete(_publicStorageNoticeKey);
  }

  Future<String?> _read(String key) async {
    try {
      return await _storage.read(key: key);
    } on Object catch (error) {
      _logger.warning('Secure storage read failed for "$key": $error');
      return null;
    }
  }

  Future<void> _write(String key, String? value) async {
    try {
      if (value == null) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: value);
      }
    } on Object catch (error) {
      _logger.warning('Secure storage write failed for "$key": $error');
    }
  }

  Future<void> _delete(String key) => _write(key, null);
}

class CachedOwner {
  const CachedOwner({required this.uid, required this.email, this.displayName});

  final String uid;
  final String email;
  final String? displayName;
}
