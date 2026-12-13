import 'package:firebase_auth/firebase_auth.dart';
import 'package:get_it/get_it.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/services/app_logger.dart';
import '../core/services/biometric_auth_service.dart';
import '../core/services/device_info_service.dart';
import '../core/services/notification_service.dart';
import '../core/services/permission_service.dart';
import '../core/services/secure_store_service.dart';
import '../data/database/app_database.dart';
import '../data/database/database_service.dart';
import '../data/repositories/firebase_auth_repository.dart';
import '../data/repositories/local_feedback_repository.dart';
import '../data/services/csv_export_service.dart';
import '../data/services/media_file_service.dart';
import '../data/services/media_picker_service.dart';
import '../data/services/public_storage_service.dart';
import '../domain/repositories/auth_repository.dart';
import '../domain/repositories/feedback_repository.dart';
import '../domain/usecases/attach_media.dart';
import '../domain/usecases/export_feedback.dart';
import '../domain/usecases/manage_feedback_history.dart';
import '../domain/usecases/submit_feedback.dart';

final GetIt sl = GetIt.instance;

/// Wires the object graph.
///
/// Registered bottom-up: platform services, then the database, then
/// repositories, then use cases. Repositories are registered against their
/// domain interfaces, so no widget or BLoC can reach a concrete Firebase or
/// Drift type even by accident.
///
/// BLoCs are not registered here — they are created by the widget tree through
/// `BlocProvider`, which is what gives them a lifecycle tied to the screen
/// that owns them.
Future<void> configureDependencies() async {
  if (sl.isRegistered<AppLogger>()) return;

  // ---- Core -------------------------------------------------------------
  sl.registerLazySingleton<AppLogger>(AppLogger.new);
  sl.registerLazySingleton<NotificationService>(NotificationService.new);
  sl.registerLazySingleton<SecureStoreService>(
    () => SecureStoreService(logger: sl()),
  );
  sl.registerLazySingleton<DeviceInfoService>(
    () => DeviceInfoService(logger: sl()),
  );
  sl.registerLazySingleton<BiometricAuthService>(
    () => BiometricAuthService(logger: sl()),
  );
  sl.registerLazySingleton<PermissionService>(
    () => PermissionService(logger: sl()),
  );

  // ---- Database ---------------------------------------------------------
  sl.registerLazySingleton<AppDatabase>(AppDatabase.new);
  sl.registerLazySingleton<DatabaseService>(() => DatabaseService(sl()));

  // ---- Platform-facing data services ------------------------------------
  sl.registerLazySingleton<MediaFileService>(
    () => MediaFileService(logger: sl()),
  );
  sl.registerLazySingleton<MediaPickerService>(
    () => MediaPickerService(logger: sl()),
  );
  sl.registerLazySingleton<PublicStorageService>(
    () => PublicStorageService(logger: sl(), permissionService: sl()),
  );
  sl.registerLazySingleton<CsvExportService>(
    () => CsvExportService(logger: sl(), publicStorage: sl()),
  );

  // ---- Firebase / Google ------------------------------------------------
  sl.registerLazySingleton<FirebaseAuth>(() => FirebaseAuth.instance);
  sl.registerLazySingleton<GoogleSignIn>(() => GoogleSignIn.instance);

  // ---- Repositories -----------------------------------------------------
  sl.registerLazySingleton<AuthRepository>(
    () => FirebaseAuthRepository(
      firebaseAuth: sl(),
      googleSignIn: sl(),
      secureStore: sl(),
      logger: sl(),
    ),
  );
  sl.registerLazySingleton<FeedbackRepository>(
    () => LocalFeedbackRepository(
      databaseService: sl(),
      mediaFileService: sl(),
      publicStorageService: sl(),
      authRepository: sl(),
      logger: sl(),
    ),
  );

  // ---- Use cases --------------------------------------------------------
  sl.registerLazySingleton<SubmitFeedback>(
    () => SubmitFeedback(repository: sl()),
  );
  sl.registerLazySingleton<AttachMedia>(
    () => AttachMedia(pickerService: sl(), fileService: sl()),
  );
  sl.registerLazySingleton<LoadFeedbackHistory>(
    () => LoadFeedbackHistory(sl()),
  );
  sl.registerLazySingleton<DeleteFeedbackEntry>(
    () => DeleteFeedbackEntry(sl()),
  );
  sl.registerLazySingleton<CountFeedbackEntries>(
    () => CountFeedbackEntries(sl()),
  );
  sl.registerLazySingleton<RemovePublicMediaCopies>(
    () => RemovePublicMediaCopies(sl()),
  );
  sl.registerLazySingleton<CleanUpOrphanedMedia>(
    () => CleanUpOrphanedMedia(sl()),
  );
  sl.registerLazySingleton<ExportFeedback>(
    () => ExportFeedback(
      authRepository: sl(),
      feedbackRepository: sl(),
      biometricAuthService: sl(),
      csvExportService: sl(),
      logger: sl(),
    ),
  );
}

/// Releases everything. Used by tests between cases.
Future<void> resetDependencies() async {
  if (sl.isRegistered<AppDatabase>()) {
    await sl<AppDatabase>().close();
  }
  await sl.reset();
}
