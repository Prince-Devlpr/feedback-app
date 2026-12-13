import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/app.dart';
import 'config/dependency_injection.dart';
import 'core/errors/failures.dart';
import 'core/services/app_logger.dart';
import 'data/services/public_storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await configureDependencies();
  final logger = sl<AppLogger>();

  // Uncaught framework and isolate errors are logged through the redacting
  // logger rather than printed raw, so a stack trace carrying personal data
  // does not end up in logcat in a release build.
  FlutterError.onError = (details) {
    logger.error(
      'Uncaught framework error',
      error: details.exception,
      stackTrace: details.stack,
    );
    if (kDebugMode) FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    logger.error('Uncaught async error', error: error, stackTrace: stack);
    return true;
  };

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ),
  );

  final startupFailure = await _initialisePlatform(logger);

  runApp(FeedbackCollectorApp(startupFailure: startupFailure));
}

/// Brings up Firebase and shared storage.
///
/// A missing Firebase configuration is reported rather than thrown: the app
/// still starts, and the login screen explains exactly what is missing. That
/// is the honest behaviour — the alternative is a crash on launch or, worse, a
/// sign-in button that silently does nothing.
Future<Failure?> _initialisePlatform(AppLogger logger) async {
  Failure? failure;

  try {
    // Options come from `google-services.json` / `GoogleService-Info.plist`,
    // which are not committed. See README.md.
    await Firebase.initializeApp();
    logger.info('Firebase initialised.');
  } on FirebaseException catch (error) {
    logger.error('Firebase initialisation failed: ${error.code}');
    failure = const ConfigurationFailure(
      'Firebase is not configured for this build, so Google Sign-In is '
      'unavailable. Add google-services.json (Android) or '
      'GoogleService-Info.plist (iOS) and rebuild — see README.md.',
    );
  } on Object catch (error, stackTrace) {
    logger.error(
      'Firebase initialisation failed',
      error: error,
      stackTrace: stackTrace,
    );
    failure = const ConfigurationFailure(
      'Firebase could not be started, so Google Sign-In is unavailable. See '
      'README.md for the required configuration.',
    );
  }

  // MediaStore needs its SDK level and app folder before the first public
  // write. Failing here only costs the public copies, so it never blocks
  // startup.
  try {
    await sl<PublicStorageService>().initialize();
  } on Object catch (error) {
    logger.warning('Shared storage could not be initialised: $error');
  }

  return failure;
}
