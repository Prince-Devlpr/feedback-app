import 'package:bloc_test/bloc_test.dart';
import 'package:feedback_app/app/configuration/app_config.dart';
import 'package:feedback_app/core/errors/failures.dart';
import 'package:feedback_app/core/utils/result.dart';
import 'package:feedback_app/data/services/media_picker_service.dart';
import 'package:feedback_app/domain/entities/media_attachment.dart';
import 'package:feedback_app/domain/usecases/attach_media.dart';
import 'package:feedback_app/features/media_collection/bloc/media_collection_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/test_doubles.dart';

class _MockAttachMedia extends Mock implements AttachMedia {}

void main() {
  late _MockAttachMedia attachMedia;

  MediaCollectionBloc build() => MediaCollectionBloc(attachMedia: attachMedia);

  void stubPick(AttachMediaOutcome outcome) {
    when(
      () => attachMedia(
        type: any(named: 'type'),
        source: any(named: 'source'),
        existing: any(named: 'existing'),
      ),
    ).thenAnswer((_) async => Result.success(outcome));
  }

  setUpAll(() {
    registerFallbackValue(MediaType.image);
    registerFallbackValue(MediaPickSource.gallery);
    registerFallbackValue(<MediaAttachment>[]);
    registerFallbackValue(testAttachment());
  });

  setUp(() {
    attachMedia = _MockAttachMedia();
    when(() => attachMedia.discard(any())).thenAnswer((_) async {});
  });

  group('starting', () {
    blocTest<MediaCollectionBloc, MediaCollectionState>(
      'begins with nothing attached',
      build: build,
      verify: (bloc) {
        expect(bloc.state.attachments, isEmpty);
        expect(bloc.state.canAddMore, isTrue);
        expect(bloc.state.remainingSlots, AppConfig.maxAttachmentsPerReport);
      },
    );

    blocTest<MediaCollectionBloc, MediaCollectionState>(
      'adopts the attachments already in the draft',
      build: build,
      act: (bloc) => bloc.add(
        MediaCollectionStarted([
          testAttachment(id: 'a'),
          testAttachment(id: 'b', type: MediaType.video),
        ]),
      ),
      verify: (bloc) {
        expect(bloc.state.attachments, hasLength(2));
        expect(bloc.state.imageCount, 1);
        expect(bloc.state.videoCount, 1);
        expect(
          bloc.state.remainingSlots,
          AppConfig.maxAttachmentsPerReport - 2,
        );
      },
    );
  });

  group('picking', () {
    blocTest<MediaCollectionBloc, MediaCollectionState>(
      'adds what was picked and records which one is newest',
      build: () {
        stubPick(AttachMediaOutcome(attached: [testAttachment(id: 'new')]));
        return build();
      },
      act: (bloc) => bloc.add(
        const MediaRequested(
          type: MediaType.image,
          source: MediaPickSource.gallery,
        ),
      ),
      verify: (bloc) {
        expect(bloc.state.attachments.map((a) => a.id), ['new']);
        expect(bloc.state.lastAddedId, 'new');
        expect(bloc.state.isPicking, isFalse);
      },
    );

    blocTest<MediaCollectionBloc, MediaCollectionState>(
      'treats a cancelled picker as normal, not as an error',
      build: () {
        stubPick(const AttachMediaOutcome(attached: [], cancelled: true));
        return build();
      },
      act: (bloc) => bloc.add(
        const MediaRequested(
          type: MediaType.image,
          source: MediaPickSource.gallery,
        ),
      ),
      verify: (bloc) {
        expect(bloc.state.failure, isNull);
        expect(bloc.state.notices, isEmpty);
        expect(bloc.state.attachments, isEmpty);
        expect(bloc.state.isPicking, isFalse);
      },
    );

    blocTest<MediaCollectionBloc, MediaCollectionState>(
      'reports per-file rejections as notices, keeping what did work',
      build: () {
        stubPick(
          AttachMediaOutcome(
            attached: [testAttachment(id: 'ok')],
            rejected: const [
              'notes.pdf is not an image or video.',
              'clip.mp4 is larger than 50 MB.',
            ],
          ),
        );
        return build();
      },
      act: (bloc) => bloc.add(
        const MediaRequested(
          type: MediaType.image,
          source: MediaPickSource.gallery,
        ),
      ),
      verify: (bloc) {
        expect(bloc.state.attachments, hasLength(1));
        expect(bloc.state.notices, hasLength(2));
        expect(bloc.state.failure, isNull);
      },
    );

    blocTest<MediaCollectionBloc, MediaCollectionState>(
      'surfaces a permission refusal as a failure',
      build: () {
        when(
          () => attachMedia(
            type: any(named: 'type'),
            source: any(named: 'source'),
            existing: any(named: 'existing'),
          ),
        ).thenAnswer(
          (_) async => const Result.failure(
            PermissionFailure(
              'Allow photo access to attach a screenshot.',
              permanentlyDenied: true,
            ),
          ),
        );
        return build();
      },
      act: (bloc) => bloc.add(
        const MediaRequested(
          type: MediaType.image,
          source: MediaPickSource.gallery,
        ),
      ),
      verify: (bloc) {
        expect(bloc.state.failure, isA<PermissionFailure>());
        expect(bloc.state.isPicking, isFalse);
      },
    );

    blocTest<MediaCollectionBloc, MediaCollectionState>(
      'passes the existing attachments on, so duplicates can be spotted',
      build: () {
        stubPick(const AttachMediaOutcome(attached: []));
        return build();
      },
      act: (bloc) => bloc
        ..add(MediaCollectionStarted([testAttachment(id: 'a')]))
        ..add(
          const MediaRequested(
            type: MediaType.image,
            source: MediaPickSource.gallery,
          ),
        ),
      verify: (bloc) {
        final existing =
            verify(
                  () => attachMedia(
                    type: any(named: 'type'),
                    source: any(named: 'source'),
                    existing: captureAny(named: 'existing'),
                  ),
                ).captured.single
                as List<MediaAttachment>;
        expect(existing.map((a) => a.id), ['a']);
      },
    );
  });

  group('removing', () {
    blocTest<MediaCollectionBloc, MediaCollectionState>(
      'drops the attachment and deletes its private file at once',
      build: () => build(),
      act: (bloc) => bloc
        ..add(
          MediaCollectionStarted([
            testAttachment(id: 'a'),
            testAttachment(id: 'b'),
          ]),
        )
        ..add(MediaRemoved(testAttachment(id: 'a'))),
      verify: (bloc) {
        expect(bloc.state.attachments.map((a) => a.id), ['b']);
        verify(() => attachMedia.discard(any())).called(1);
      },
    );

    blocTest<MediaCollectionBloc, MediaCollectionState>(
      'frees up a slot again',
      build: () => build(),
      act: (bloc) => bloc
        ..add(
          MediaCollectionStarted([
            for (var i = 0; i < AppConfig.maxAttachmentsPerReport; i++)
              testAttachment(id: 'a$i'),
          ]),
        )
        ..add(MediaRemoved(testAttachment(id: 'a0'))),
      verify: (bloc) {
        expect(bloc.state.canAddMore, isTrue);
        expect(bloc.state.remainingSlots, 1);
      },
    );
  });

  group('totals', () {
    blocTest<MediaCollectionBloc, MediaCollectionState>(
      'add up the attached bytes',
      build: build,
      act: (bloc) => bloc.add(
        MediaCollectionStarted([
          testAttachment(id: 'a', sizeBytes: 1000),
          testAttachment(id: 'b', sizeBytes: 2500),
        ]),
      ),
      verify: (bloc) => expect(bloc.state.totalBytes, 3500),
    );
  });

  group('notices', () {
    blocTest<MediaCollectionBloc, MediaCollectionState>(
      'can be cleared once shown, so a snackbar is not repeated',
      build: () {
        stubPick(
          const AttachMediaOutcome(attached: [], rejected: ['nope.pdf']),
        );
        return build();
      },
      act: (bloc) => bloc
        ..add(
          const MediaRequested(
            type: MediaType.image,
            source: MediaPickSource.gallery,
          ),
        )
        ..add(const MediaNoticeCleared()),
      verify: (bloc) {
        expect(bloc.state.notices, isEmpty);
        expect(bloc.state.failure, isNull);
      },
    );
  });
}
