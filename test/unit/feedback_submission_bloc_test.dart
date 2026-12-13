import 'package:bloc_test/bloc_test.dart';
import 'package:feedback_app/core/errors/failures.dart';
import 'package:feedback_app/core/utils/result.dart';
import 'package:feedback_app/domain/entities/media_attachment.dart';
import 'package:feedback_app/domain/entities/submission_outcome.dart';
import 'package:feedback_app/domain/entities/submitter_details.dart';
import 'package:feedback_app/domain/usecases/attach_media.dart';
import 'package:feedback_app/domain/usecases/submit_feedback.dart';
import 'package:feedback_app/features/feedback_submission/bloc/feedback_submission_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/test_doubles.dart';

class _MockSubmitFeedback extends Mock implements SubmitFeedback {}

class _MockAttachMedia extends Mock implements AttachMedia {}

void main() {
  late _MockSubmitFeedback submitFeedback;
  late _MockAttachMedia attachMedia;

  FeedbackSubmissionBloc build() => FeedbackSubmissionBloc(
    submitFeedback: submitFeedback,
    attachMedia: attachMedia,
  );

  void stubSuccess() {
    when(
      () => submitFeedback(
        submitter: any(named: 'submitter'),
        description: any(named: 'description'),
        device: any(named: 'device'),
        attachments: any(named: 'attachments'),
        reportId: any(named: 'reportId'),
      ),
    ).thenAnswer(
      (_) async => Result.success(SubmissionOutcome(entry: testEntry())),
    );
  }

  setUpAll(() {
    registerFallbackValue(testSubmitter);
    registerFallbackValue(testDevice);
    registerFallbackValue(<MediaAttachment>[]);
    registerFallbackValue(testAttachment());
    registerFallbackValue(<MediaAttachment>[testAttachment()]);
  });

  setUp(() {
    submitFeedback = _MockSubmitFeedback();
    attachMedia = _MockAttachMedia();
    when(() => attachMedia.discardAll(any())).thenAnswer((_) async {});
    when(() => attachMedia.discard(any())).thenAnswer((_) async {});
  });

  group('the draft', () {
    blocTest<FeedbackSubmissionBloc, FeedbackSubmissionState>(
      'starts empty',
      build: build,
      verify: (bloc) {
        expect(bloc.state.draft.isEmpty, isTrue);
        expect(bloc.state.draft.isComplete, isFalse);
        expect(bloc.state.status, FeedbackSubmissionStatus.editing);
      },
    );

    blocTest<FeedbackSubmissionBloc, FeedbackSubmissionState>(
      'fills up a step at a time and becomes complete',
      build: build,
      act: (bloc) => bloc
        ..add(const SubmitterDetailsProvided(testSubmitter))
        ..add(
          BugDescriptionProvided(
            description: 'The export button does nothing when tapped twice.',
            device: testDevice,
          ),
        ),
      verify: (bloc) {
        expect(bloc.state.draft.hasSubmitter, isTrue);
        expect(bloc.state.draft.hasDescription, isTrue);
        expect(bloc.state.draft.isComplete, isTrue);
      },
    );

    blocTest<FeedbackSubmissionBloc, FeedbackSubmissionState>(
      'trims the submitter details it keeps',
      build: build,
      act: (bloc) => bloc.add(
        const SubmitterDetailsProvided(
          SubmitterDetails(
            name: '  Jordan Mensah ',
            email: ' jordan@example.com ',
            contact: ' 9876543210 ',
          ),
        ),
      ),
      verify: (bloc) =>
          expect(bloc.state.draft.submitter?.name, 'Jordan Mensah'),
    );

    blocTest<FeedbackSubmissionBloc, FeedbackSubmissionState>(
      'replaces the attachment list wholesale',
      build: build,
      act: (bloc) => bloc
        ..add(AttachmentsProvided([testAttachment(id: 'a')]))
        ..add(
          AttachmentsProvided([
            testAttachment(id: 'b'),
            testAttachment(id: 'c'),
          ]),
        ),
      verify: (bloc) {
        expect(bloc.state.draft.attachments.map((a) => a.id), ['b', 'c']);
      },
    );
  });

  group('submit', () {
    blocTest<FeedbackSubmissionBloc, FeedbackSubmissionState>(
      'stores the report and reports success with the outcome',
      build: () {
        stubSuccess();
        return build();
      },
      act: (bloc) => bloc
        ..add(const SubmitterDetailsProvided(testSubmitter))
        ..add(
          BugDescriptionProvided(
            description: 'The export button does nothing when tapped twice.',
            device: testDevice,
          ),
        )
        ..add(const FeedbackSubmitted()),
      verify: (bloc) {
        expect(bloc.state.isSuccess, isTrue);
        expect(bloc.state.outcome, isNotNull);
      },
    );

    blocTest<FeedbackSubmissionBloc, FeedbackSubmissionState>(
      'refuses an incomplete draft without calling the use case',
      build: () {
        stubSuccess();
        return build();
      },
      act: (bloc) => bloc
        ..add(const SubmitterDetailsProvided(testSubmitter))
        ..add(const FeedbackSubmitted()),
      verify: (bloc) {
        expect(bloc.state.isSuccess, isFalse);
        verifyNever(
          () => submitFeedback(
            submitter: any(named: 'submitter'),
            description: any(named: 'description'),
            device: any(named: 'device'),
            attachments: any(named: 'attachments'),
            reportId: any(named: 'reportId'),
          ),
        );
      },
    );

    blocTest<FeedbackSubmissionBloc, FeedbackSubmissionState>(
      'reuses one report id across retries, so a report cannot be stored twice',
      build: () {
        var calls = 0;
        when(
          () => submitFeedback(
            submitter: any(named: 'submitter'),
            description: any(named: 'description'),
            device: any(named: 'device'),
            attachments: any(named: 'attachments'),
            reportId: any(named: 'reportId'),
          ),
        ).thenAnswer((_) async {
          calls++;
          if (calls == 1) {
            return const Result.failure(DatabaseFailure('write failed'));
          }
          return Result.success(SubmissionOutcome(entry: testEntry()));
        });
        return build();
      },
      act: (bloc) => bloc
        ..add(const SubmitterDetailsProvided(testSubmitter))
        ..add(
          BugDescriptionProvided(
            description: 'The export button does nothing when tapped twice.',
            device: testDevice,
          ),
        )
        ..add(const FeedbackSubmitted())
        ..add(const FeedbackSubmitted()),
      verify: (bloc) {
        expect(bloc.state.isSuccess, isTrue);
        final ids = verify(
          () => submitFeedback(
            submitter: any(named: 'submitter'),
            description: any(named: 'description'),
            device: any(named: 'device'),
            attachments: any(named: 'attachments'),
            reportId: captureAny(named: 'reportId'),
          ),
        ).captured;
        expect(ids, hasLength(2));
        expect(ids.first, ids.last);
        expect(ids.first, isNotNull);
      },
    );

    blocTest<FeedbackSubmissionBloc, FeedbackSubmissionState>(
      'surfaces a failure instead of claiming the report was saved',
      build: () {
        when(
          () => submitFeedback(
            submitter: any(named: 'submitter'),
            description: any(named: 'description'),
            device: any(named: 'device'),
            attachments: any(named: 'attachments'),
            reportId: any(named: 'reportId'),
          ),
        ).thenAnswer(
          (_) async => const Result.failure(
            DatabaseFailure('That report could not be saved.'),
          ),
        );
        return build();
      },
      act: (bloc) => bloc
        ..add(const SubmitterDetailsProvided(testSubmitter))
        ..add(
          BugDescriptionProvided(
            description: 'The export button does nothing when tapped twice.',
            device: testDevice,
          ),
        )
        ..add(const FeedbackSubmitted()),
      verify: (bloc) {
        expect(bloc.state.status, FeedbackSubmissionStatus.failure);
        expect(bloc.state.isSuccess, isFalse);
        expect(bloc.state.outcome, isNull);
        expect(bloc.state.failure, isA<DatabaseFailure>());
      },
    );
  });

  group('discard', () {
    blocTest<FeedbackSubmissionBloc, FeedbackSubmissionState>(
      'clears the draft and deletes the files of an unsaved report',
      build: build,
      act: (bloc) => bloc
        ..add(const SubmitterDetailsProvided(testSubmitter))
        ..add(AttachmentsProvided([testAttachment()]))
        ..add(const FeedbackDraftDiscarded()),
      verify: (bloc) {
        expect(bloc.state.draft.isEmpty, isTrue);
        verify(() => attachMedia.discardAll(any())).called(1);
      },
    );

    blocTest<FeedbackSubmissionBloc, FeedbackSubmissionState>(
      'keeps the files of a report that was saved',
      build: () {
        stubSuccess();
        return build();
      },
      act: (bloc) => bloc
        ..add(const SubmitterDetailsProvided(testSubmitter))
        ..add(
          BugDescriptionProvided(
            description: 'The export button does nothing when tapped twice.',
            device: testDevice,
          ),
        )
        ..add(AttachmentsProvided([testAttachment()]))
        ..add(const FeedbackSubmitted())
        ..add(const FeedbackDraftDiscarded()),
      verify: (bloc) {
        // The files now belong to a stored report, so deleting them here
        // would leave the history pointing at nothing.
        expect(bloc.state.draft.isEmpty, isTrue);
        verifyNever(() => attachMedia.discardAll(any()));
      },
    );

    blocTest<FeedbackSubmissionBloc, FeedbackSubmissionState>(
      'returns to the editing state, ready for the next person',
      build: () {
        stubSuccess();
        return build();
      },
      act: (bloc) => bloc
        ..add(const SubmitterDetailsProvided(testSubmitter))
        ..add(
          BugDescriptionProvided(
            description: 'The export button does nothing when tapped twice.',
            device: testDevice,
          ),
        )
        ..add(const FeedbackSubmitted())
        ..add(const FeedbackDraftDiscarded()),
      verify: (bloc) {
        expect(bloc.state.status, FeedbackSubmissionStatus.editing);
        expect(bloc.state.outcome, isNull);
        expect(bloc.state.draft.submitter, isNull);
      },
    );
  });
}
