import 'package:bloc_test/bloc_test.dart';
import 'package:feedback_app/app/configuration/app_config.dart';
import 'package:feedback_app/core/services/device_info_service.dart';
import 'package:feedback_app/domain/entities/device_snapshot.dart';
import 'package:feedback_app/features/bug_description/bloc/bug_description_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/test_doubles.dart';

class _MockDeviceInfoService extends Mock implements DeviceInfoService {}

void main() {
  late _MockDeviceInfoService deviceInfo;

  BugDescriptionBloc build() =>
      BugDescriptionBloc(deviceInfoService: deviceInfo);

  final valid = 'The export button does nothing when I tap it twice quickly.';

  setUp(() {
    deviceInfo = _MockDeviceInfoService();
    when(
      () => deviceInfo.currentSnapshot(),
    ).thenAnswer((_) async => testDevice);
  });

  group('starting', () {
    blocTest<BugDescriptionBloc, BugDescriptionState>(
      'reads the device details so the report records them',
      build: build,
      act: (bloc) => bloc.add(const BugDescriptionStarted()),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) {
        expect(bloc.state.device, testDevice);
        verify(() => deviceInfo.currentSnapshot()).called(1);
      },
    );

    blocTest<BugDescriptionBloc, BugDescriptionState>(
      'restores a description the owner had already typed',
      build: build,
      act: (bloc) =>
          bloc.add(BugDescriptionStarted(existingDescription: valid)),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) {
        expect(bloc.state.description, valid);
        expect(bloc.state.isValid, isTrue);
        // Restoring is not the same as typing: no error is shown yet.
        expect(bloc.state.visibleError, isNull);
      },
    );

    blocTest<BugDescriptionBloc, BugDescriptionState>(
      'still works when the device details cannot be read',
      build: () {
        when(
          () => deviceInfo.currentSnapshot(),
        ).thenAnswer((_) async => DeviceSnapshot.unknown());
        return build();
      },
      act: (bloc) => bloc.add(const BugDescriptionStarted()),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) {
        expect(bloc.state.device, isNotNull);
        expect(bloc.state.device!.model, isNotEmpty);
      },
    );
  });

  group('the character meter', () {
    blocTest<BugDescriptionBloc, BugDescriptionState>(
      'counts what has been typed and how much is still needed',
      build: build,
      act: (bloc) => bloc.add(const BugDescriptionChanged('Five.')),
      verify: (bloc) {
        expect(bloc.state.characterCount, 5);
        expect(
          bloc.state.remainingToMinimum,
          AppConfig.minDescriptionLength - 5,
        );
        expect(bloc.state.minimumProgress, closeTo(5 / 20, 0.001));
      },
    );

    blocTest<BugDescriptionBloc, BugDescriptionState>(
      'stops at full once the minimum is reached',
      build: build,
      act: (bloc) => bloc.add(BugDescriptionChanged(valid)),
      verify: (bloc) {
        expect(bloc.state.remainingToMinimum, 0);
        expect(bloc.state.minimumProgress, 1.0);
      },
    );
  });

  group('validation', () {
    blocTest<BugDescriptionBloc, BugDescriptionState>(
      'rejects a description that is too short',
      build: build,
      act: (bloc) => bloc.add(const BugDescriptionChanged('broken')),
      verify: (bloc) {
        expect(bloc.state.isValid, isFalse);
        expect(bloc.state.descriptionError, isNotNull);
      },
    );

    blocTest<BugDescriptionBloc, BugDescriptionState>(
      'rejects a description over the maximum length',
      build: build,
      act: (bloc) => bloc.add(
        BugDescriptionChanged('x' * (AppConfig.maxDescriptionLength + 1)),
      ),
      verify: (bloc) => expect(bloc.state.isValid, isFalse),
    );

    blocTest<BugDescriptionBloc, BugDescriptionState>(
      'keeps the error hidden until the field is left or submit is pressed',
      build: build,
      act: (bloc) => bloc.add(const BugDescriptionChanged('broken')),
      verify: (bloc) => expect(bloc.state.visibleError, isNull),
    );

    blocTest<BugDescriptionBloc, BugDescriptionState>(
      'shows the error after the field loses focus',
      build: build,
      act: (bloc) => bloc
        ..add(const BugDescriptionChanged('broken'))
        ..add(const BugDescriptionBlurred()),
      verify: (bloc) => expect(bloc.state.visibleError, isNotNull),
    );
  });

  group('submit', () {
    blocTest<BugDescriptionBloc, BugDescriptionState>(
      'accepts a valid description once',
      build: build,
      act: (bloc) => bloc
        ..add(const BugDescriptionStarted())
        ..add(BugDescriptionChanged(valid))
        ..add(const BugDescriptionSubmitted()),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) => expect(bloc.state.accepted, isTrue),
    );

    blocTest<BugDescriptionBloc, BugDescriptionState>(
      'refuses a short description and shows why',
      build: build,
      act: (bloc) => bloc
        ..add(const BugDescriptionChanged('broken'))
        ..add(const BugDescriptionSubmitted()),
      verify: (bloc) {
        expect(bloc.state.accepted, isFalse);
        expect(bloc.state.visibleError, isNotNull);
      },
    );

    blocTest<BugDescriptionBloc, BugDescriptionState>(
      'clears the one-shot accept flag on the next edit',
      build: build,
      act: (bloc) => bloc
        ..add(const BugDescriptionStarted())
        ..add(BugDescriptionChanged(valid))
        ..add(const BugDescriptionSubmitted())
        ..add(BugDescriptionChanged('$valid And again.')),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) => expect(bloc.state.accepted, isFalse),
    );
  });
}
