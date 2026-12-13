import 'package:feedback_app/app/configuration/app_config.dart';
import 'package:feedback_app/app/theme/app_theme.dart';
import 'package:feedback_app/core/errors/failures.dart';
import 'package:feedback_app/core/services/notification_service.dart';
import 'package:feedback_app/core/utils/result.dart';
import 'package:feedback_app/domain/entities/media_attachment.dart';
import 'package:feedback_app/domain/entities/submission_outcome.dart';
import 'package:feedback_app/domain/usecases/attach_media.dart';
import 'package:feedback_app/domain/usecases/submit_feedback.dart';
import 'package:feedback_app/features/feedback_submission/bloc/feedback_submission_bloc.dart';
import 'package:feedback_app/features/feedback_submission/presentation/thank_you_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/test_doubles.dart';

class _MockSubmitFeedback extends Mock implements SubmitFeedback {}

class _MockAttachMedia extends Mock implements AttachMedia {}

/// Screen 5 is the one screen that navigates on a timer, so the tests here are
/// mostly about that timer: it must fire once, it must be cancelled when the
/// screen goes away, and the button must not be able to double-navigate with
/// it.
void main() {
  late _MockSubmitFeedback submitFeedback;
  late _MockAttachMedia attachMedia;
  late FeedbackSubmissionBloc bloc;
  late List<String> visitedRoutes;

  setUpAll(() {
    registerFallbackValue(testSubmitter);
    registerFallbackValue(testDevice);
    registerFallbackValue(<MediaAttachment>[]);
  });

  setUp(() {
    submitFeedback = _MockSubmitFeedback();
    attachMedia = _MockAttachMedia();
    visitedRoutes = [];

    when(() => attachMedia.discardAll(any())).thenAnswer((_) async {});
    when(
      () => submitFeedback(
        submitter: any(named: 'submitter'),
        description: any(named: 'description'),
        device: any(named: 'device'),
        attachments: any(named: 'attachments'),
        reportId: any(named: 'reportId'),
      ),
    ).thenAnswer(
      (_) async => Result.success(
        SubmissionOutcome(
          entry: testEntry(attachments: [testAttachment()]),
          publicDisplayPath: 'Download/FeedbackCollector/Media',
        ),
      ),
    );

    bloc = FeedbackSubmissionBloc(
      submitFeedback: submitFeedback,
      attachMedia: attachMedia,
    );

    // The page reads the notification service from the locator.
    if (!GetIt.I.isRegistered<NotificationService>()) {
      GetIt.I.registerLazySingleton<NotificationService>(
        NotificationService.new,
      );
    }
  });

  tearDown(() async {
    await bloc.close();
    GetIt.I.reset();
  });

  /// Pumps the page inside a router, recording where it navigates to.
  Future<void> pumpPage(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: '/thank-you',
      routes: [
        GoRoute(
          path: '/thank-you',
          builder: (context, state) {
            visitedRoutes.add('/thank-you');
            return const ThankYouPage();
          },
        ),
        GoRoute(
          path: '/collect/details',
          builder: (context, state) {
            visitedRoutes.add('/collect/details');
            return const Scaffold(body: Text('User Details'));
          },
        ),
        GoRoute(
          path: '/history',
          builder: (context, state) {
            visitedRoutes.add('/history');
            return const Scaffold(body: Text('History'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      BlocProvider.value(
        value: bloc,
        child: MaterialApp.router(routerConfig: router, theme: AppTheme.light),
      ),
    );
  }

  /// Disposes the page, which cancels the countdown. Tests that stop while
  /// the countdown is still running must call this, or the test binding
  /// reports a pending timer.
  Future<void> closePage(WidgetTester tester) async {
    // The staggered entrance animations schedule their own delays, so time is
    // advanced past them before the tree goes away; otherwise the binding
    // reports them as timers left pending by the disposal.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> submitSuccessfully(WidgetTester tester) async {
    bloc
      ..add(const SubmitterDetailsProvided(testSubmitter))
      ..add(
        BugDescriptionProvided(
          description: 'The export button does nothing when tapped twice.',
          device: testDevice,
        ),
      )
      ..add(const FeedbackSubmitted());

    // The submission resolves through real asynchrony, which the widget
    // tester's fake clock does not drive, so it is awaited in the real zone
    // first. pumpAndSettle is unusable here: the countdown's periodic timer
    // never lets the tree go quiet.
    await tester.runAsync(() async {
      await bloc.stream
          .firstWhere(
            (state) =>
                state.status == FeedbackSubmissionStatus.success ||
                state.status == FeedbackSubmissionStatus.failure,
          )
          .timeout(const Duration(seconds: 5));
    });
    await tester.pump();
  }

  group('while the report is being saved', () {
    testWidgets('shows progress rather than a premature thank-you', (
      tester,
    ) async {
      await pumpPage(tester);
      await tester.pump();

      expect(find.textContaining('Saving the report'), findsOneWidget);
      expect(find.text('Thank you!'), findsNothing);
    });
  });

  group('once the report is stored', () {
    testWidgets('confirms it and names where the copies went', (tester) async {
      await pumpPage(tester);
      await submitSuccessfully(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Thank you!'), findsOneWidget);
      expect(find.textContaining('saved on this device'), findsOneWidget);
      expect(
        find.textContaining('Download/FeedbackCollector/Media'),
        findsOneWidget,
      );

      await closePage(tester);
    });

    testWidgets('names the submitter and the attachment count', (tester) async {
      await pumpPage(tester);
      await submitSuccessfully(tester);
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Jordan Mensah'), findsOneWidget);
      expect(find.text('1 file'), findsOneWidget);

      await closePage(tester);
    });
  });

  group('the countdown', () {
    testWidgets('is visible and counts down', (tester) async {
      await pumpPage(tester);
      await submitSuccessfully(tester);
      await tester.pump(const Duration(milliseconds: 100));

      final seconds = AppConfig.thankYouRedirectDelay.inSeconds;
      expect(find.textContaining('in $seconds second'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('in ${seconds - 1} second'), findsOneWidget);

      await closePage(tester);
    });

    testWidgets('redirects to User Details when it runs out', (tester) async {
      await pumpPage(tester);
      await submitSuccessfully(tester);
      await tester.pump(const Duration(milliseconds: 100));

      expect(visitedRoutes, isNot(contains('/collect/details')));

      await tester.pump(AppConfig.thankYouRedirectDelay);
      await tester.pumpAndSettle();

      expect(visitedRoutes, contains('/collect/details'));
      expect(find.text('User Details'), findsOneWidget);
    });

    testWidgets('arrives at a cleared draft, ready for the next person', (
      tester,
    ) async {
      await pumpPage(tester);
      await submitSuccessfully(tester);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(AppConfig.thankYouRedirectDelay);
      await tester.pumpAndSettle();

      expect(bloc.state.draft.isEmpty, isTrue);
      expect(bloc.state.status, FeedbackSubmissionStatus.editing);
    });

    testWidgets('navigates exactly once, not twice', (tester) async {
      await pumpPage(tester);
      await submitSuccessfully(tester);
      await tester.pump(const Duration(milliseconds: 100));

      // The button fires first; the timer must then find nothing left to do.
      await tester.tap(find.text('Add another report'));
      await tester.pumpAndSettle();
      await tester.pump(AppConfig.thankYouRedirectDelay * 2);
      await tester.pumpAndSettle();

      expect(
        visitedRoutes.where((route) => route == '/collect/details'),
        hasLength(1),
      );
    });

    testWidgets('is cancelled when the screen is replaced', (tester) async {
      await pumpPage(tester);
      await submitSuccessfully(tester);
      await tester.pump(const Duration(milliseconds: 100));

      // Tears the page down before the timer fires. A timer left running
      // would be reported by the test binding as a pending timer.
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pump(AppConfig.thankYouRedirectDelay * 2);

      expect(visitedRoutes, isNot(contains('/collect/details')));
    });
  });

  group('the immediate button', () {
    testWidgets('goes to User Details straight away', (tester) async {
      await pumpPage(tester);
      await submitSuccessfully(tester);
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.text('Add another report'));
      await tester.pumpAndSettle();

      expect(find.text('User Details'), findsOneWidget);
    });

    testWidgets('can go to the history instead, cancelling the timer', (
      tester,
    ) async {
      await pumpPage(tester);
      await submitSuccessfully(tester);
      await tester.pump(const Duration(milliseconds: 100));

      await tester.ensureVisible(find.text('View all reports instead'));
      await tester.pump();
      await tester.tap(find.text('View all reports instead'));
      await tester.pumpAndSettle();
      await tester.pump(AppConfig.thankYouRedirectDelay * 2);
      await tester.pumpAndSettle();

      expect(find.text('History'), findsOneWidget);
      expect(visitedRoutes, isNot(contains('/collect/details')));
    });
  });

  group('when the report could not be saved', () {
    setUp(() {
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
    });

    testWidgets('says so and offers a retry instead of thanking anyone', (
      tester,
    ) async {
      await pumpPage(tester);
      await submitSuccessfully(tester);
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('The report was not saved'), findsOneWidget);
      expect(find.text('Thank you!'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('That report could not be saved.'), findsOneWidget);
    });

    testWidgets('starts no countdown', (tester) async {
      await pumpPage(tester);
      await submitSuccessfully(tester);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(AppConfig.thankYouRedirectDelay * 2);

      expect(visitedRoutes, isNot(contains('/collect/details')));
    });

    testWidgets('retries with the same report id', (tester) async {
      await pumpPage(tester);
      await submitSuccessfully(tester);
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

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
    });
  });
}
