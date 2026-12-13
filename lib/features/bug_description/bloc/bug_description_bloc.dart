import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/configuration/app_config.dart';
import '../../../core/helpers/validators.dart';
import '../../../core/services/device_info_service.dart';
import '../../../domain/entities/device_snapshot.dart';

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

sealed class BugDescriptionEvent extends Equatable {
  const BugDescriptionEvent();

  @override
  List<Object?> get props => const [];
}

/// Reads the device context. Dispatched when the screen opens.
class BugDescriptionStarted extends BugDescriptionEvent {
  const BugDescriptionStarted({this.existingDescription = ''});

  final String existingDescription;

  @override
  List<Object?> get props => [existingDescription];
}

class BugDescriptionChanged extends BugDescriptionEvent {
  const BugDescriptionChanged(this.value);

  final String value;

  @override
  List<Object?> get props => [value];
}

class BugDescriptionBlurred extends BugDescriptionEvent {
  const BugDescriptionBlurred();
}

class BugDescriptionSubmitted extends BugDescriptionEvent {
  const BugDescriptionSubmitted();
}

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

class BugDescriptionState extends Equatable {
  const BugDescriptionState({
    this.description = '',
    this.device,
    this.isLoadingDevice = true,
    this.touched = false,
    this.submissionAttempted = false,
    this.accepted = false,
  });

  final String description;

  /// Null only while [isLoadingDevice] is true; the service falls back to
  /// "Unknown" values rather than failing, so this never stays null.
  final DeviceSnapshot? device;

  final bool isLoadingDevice;
  final bool touched;
  final bool submissionAttempted;
  final bool accepted;

  int get characterCount => description.trim().length;

  int get remainingToMinimum {
    final missing = AppConfig.minDescriptionLength - characterCount;
    return missing > 0 ? missing : 0;
  }

  /// 0..1, for the progress indicator under the field.
  double get minimumProgress {
    if (AppConfig.minDescriptionLength == 0) return 1;
    final ratio = characterCount / AppConfig.minDescriptionLength;
    return ratio.clamp(0.0, 1.0);
  }

  String? get descriptionError => Validators.description(description);

  bool get isValid => descriptionError == null;

  String? get visibleError {
    if (!submissionAttempted && !touched) return null;
    return descriptionError;
  }

  BugDescriptionState copyWith({
    String? description,
    DeviceSnapshot? device,
    bool? isLoadingDevice,
    bool? touched,
    bool? submissionAttempted,
    bool? accepted,
  }) {
    return BugDescriptionState(
      description: description ?? this.description,
      device: device ?? this.device,
      isLoadingDevice: isLoadingDevice ?? this.isLoadingDevice,
      touched: touched ?? this.touched,
      submissionAttempted: submissionAttempted ?? this.submissionAttempted,
      accepted: accepted ?? false,
    );
  }

  @override
  List<Object?> get props => [
    description,
    device,
    isLoadingDevice,
    touched,
    submissionAttempted,
    accepted,
  ];
}

// ---------------------------------------------------------------------------
// Bloc
// ---------------------------------------------------------------------------

/// Holds the issue description and the device context collected with it.
class BugDescriptionBloc
    extends Bloc<BugDescriptionEvent, BugDescriptionState> {
  BugDescriptionBloc({required DeviceInfoService deviceInfoService})
    : _deviceInfo = deviceInfoService,
      super(const BugDescriptionState()) {
    on<BugDescriptionStarted>(_onStarted);
    on<BugDescriptionChanged>(
      (event, emit) => emit(state.copyWith(description: event.value)),
    );
    on<BugDescriptionBlurred>(
      (event, emit) => emit(state.copyWith(touched: true)),
    );
    on<BugDescriptionSubmitted>((event, emit) {
      emit(
        state.copyWith(
          submissionAttempted: true,
          accepted: state.isValid && state.device != null,
        ),
      );
    });
  }

  final DeviceInfoService _deviceInfo;

  Future<void> _onStarted(
    BugDescriptionStarted event,
    Emitter<BugDescriptionState> emit,
  ) async {
    emit(
      state.copyWith(
        description: event.existingDescription,
        isLoadingDevice: true,
      ),
    );
    final snapshot = await _deviceInfo.currentSnapshot();
    emit(state.copyWith(device: snapshot, isLoadingDevice: false));
  }
}
