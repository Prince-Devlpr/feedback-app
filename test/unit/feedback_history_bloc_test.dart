import 'package:bloc_test/bloc_test.dart';
import 'package:feedback_app/core/errors/failures.dart';
import 'package:feedback_app/core/utils/result.dart';
import 'package:feedback_app/data/models/feedback_record.dart';
import 'package:feedback_app/domain/entities/feedback_entry.dart';
import 'package:feedback_app/domain/usecases/manage_feedback_history.dart';
import 'package:feedback_app/features/feedback_history/bloc/feedback_history_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/test_doubles.dart';

class _MockLoadHistory extends Mock implements LoadFeedbackHistory {}

class _MockDeleteEntry extends Mock implements DeleteFeedbackEntry {}

void main() {
  late _MockLoadHistory loadHistory;
  late _MockDeleteEntry deleteEntry;

  FeedbackHistoryBloc build() =>
      FeedbackHistoryBloc(loadHistory: loadHistory, deleteEntry: deleteEntry);

  void stubLoad(List<FeedbackEntry> entries) {
    when(
      () => loadHistory(
        search: any(named: 'search'),
        sort: any(named: 'sort'),
        filter: any(named: 'filter'),
      ),
    ).thenAnswer((_) async => Result.success(entries));
  }

  setUpAll(() {
    registerFallbackValue(FeedbackSort.newestFirst);
    registerFallbackValue(FeedbackFilter.all);
  });

  setUp(() {
    loadHistory = _MockLoadHistory();
    deleteEntry = _MockDeleteEntry();
  });

  group('loading', () {
    blocTest<FeedbackHistoryBloc, FeedbackHistoryState>(
      'starts in the initial state, not in an error state',
      build: build,
      verify: (bloc) {
        expect(bloc.state.status, FeedbackHistoryStatus.initial);
        expect(bloc.state.entries, isEmpty);
        expect(bloc.state.failure, isNull);
      },
    );

    blocTest<FeedbackHistoryBloc, FeedbackHistoryState>(
      'loads the reports it is given',
      build: () {
        stubLoad([testEntry(id: 'a'), testEntry(id: 'b')]);
        return build();
      },
      act: (bloc) => bloc.add(const FeedbackHistoryRequested()),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) {
        expect(bloc.state.status, FeedbackHistoryStatus.ready);
        expect(bloc.state.entries, hasLength(2));
      },
    );

    blocTest<FeedbackHistoryBloc, FeedbackHistoryState>(
      'reports a read failure rather than showing an empty list',
      build: () {
        when(
          () => loadHistory(
            search: any(named: 'search'),
            sort: any(named: 'sort'),
            filter: any(named: 'filter'),
          ),
        ).thenAnswer(
          (_) async => const Result.failure(
            DatabaseFailure('Reports could not be read.'),
          ),
        );
        return build();
      },
      act: (bloc) => bloc.add(const FeedbackHistoryRequested()),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) {
        expect(bloc.state.status, FeedbackHistoryStatus.failure);
        expect(bloc.state.failure, isA<DatabaseFailure>());
      },
    );

    blocTest<FeedbackHistoryBloc, FeedbackHistoryState>(
      'refuses to read for someone who is not signed in',
      build: () {
        when(
          () => loadHistory(
            search: any(named: 'search'),
            sort: any(named: 'sort'),
            filter: any(named: 'filter'),
          ),
        ).thenAnswer((_) async => const Result.failure(UnauthorizedFailure()));
        return build();
      },
      act: (bloc) => bloc.add(const FeedbackHistoryRequested()),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) {
        expect(bloc.state.failure, isA<UnauthorizedFailure>());
        expect(bloc.state.entries, isEmpty);
      },
    );
  });

  group('empty states', () {
    blocTest<FeedbackHistoryBloc, FeedbackHistoryState>(
      'knows the difference between "nothing collected" and "nothing matches"',
      build: () {
        stubLoad(const []);
        return build();
      },
      act: (bloc) => bloc.add(const FeedbackHistoryRequested()),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) => expect(bloc.state.hasActiveQuery, isFalse),
    );

    blocTest<FeedbackHistoryBloc, FeedbackHistoryState>(
      'treats a search term as an active query',
      build: () {
        stubLoad(const []);
        return build();
      },
      act: (bloc) => bloc.add(const FeedbackHistorySearchChanged('nothing')),
      wait: const Duration(milliseconds: 500),
      verify: (bloc) => expect(bloc.state.hasActiveQuery, isTrue),
    );

    blocTest<FeedbackHistoryBloc, FeedbackHistoryState>(
      'treats a filter as an active query',
      build: () {
        stubLoad(const []);
        return build();
      },
      act: (bloc) => bloc.add(
        const FeedbackHistoryFilterChanged(FeedbackFilter.withAttachments),
      ),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) => expect(bloc.state.hasActiveQuery, isTrue),
    );
  });

  group('search', () {
    blocTest<FeedbackHistoryBloc, FeedbackHistoryState>(
      'debounces typing into a single query',
      build: () {
        stubLoad([testEntry()]);
        return build();
      },
      act: (bloc) => bloc
        ..add(const FeedbackHistorySearchChanged('e'))
        ..add(const FeedbackHistorySearchChanged('ex'))
        ..add(const FeedbackHistorySearchChanged('exp'))
        ..add(const FeedbackHistorySearchChanged('expo')),
      wait: const Duration(milliseconds: 600),
      verify: (bloc) {
        // One query per pause, not one per keystroke.
        verify(
          () => loadHistory(
            search: any(named: 'search'),
            sort: any(named: 'sort'),
            filter: any(named: 'filter'),
          ),
        ).called(1);
        expect(bloc.state.search, 'expo');
      },
    );
  });

  group('sort and filter', () {
    blocTest<FeedbackHistoryBloc, FeedbackHistoryState>(
      'passes the chosen sort through to the query',
      build: () {
        stubLoad([testEntry()]);
        return build();
      },
      act: (bloc) => bloc.add(
        const FeedbackHistorySortChanged(FeedbackSort.submitterName),
      ),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) {
        expect(bloc.state.sort, FeedbackSort.submitterName);
        final captured = verify(
          () => loadHistory(
            search: any(named: 'search'),
            sort: captureAny(named: 'sort'),
            filter: any(named: 'filter'),
          ),
        ).captured.single;
        expect(captured, FeedbackSort.submitterName);
      },
    );

    blocTest<FeedbackHistoryBloc, FeedbackHistoryState>(
      'passes the chosen filter through to the query',
      build: () {
        stubLoad([testEntry()]);
        return build();
      },
      act: (bloc) => bloc.add(
        const FeedbackHistoryFilterChanged(FeedbackFilter.withoutAttachments),
      ),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) {
        final captured = verify(
          () => loadHistory(
            search: any(named: 'search'),
            sort: any(named: 'sort'),
            filter: captureAny(named: 'filter'),
          ),
        ).captured.single;
        expect(captured, FeedbackFilter.withoutAttachments);
      },
    );
  });

  group('delete', () {
    test('removes the report and signals the deletion exactly once', () async {
      stubLoad([testEntry(id: 'a'), testEntry(id: 'b')]);
      when(
        () => deleteEntry('a'),
      ).thenAnswer((_) async => const Result.success(null));

      final bloc = build();
      // `deletedReportId` is a one-shot signal: the page's listener sees it on
      // the state that carries it, and the follow-up re-read clears it again.
      // So the assertion is on the emitted sequence, not the resting state.
      final signals = <String?>[];
      final subscription = bloc.stream.listen(
        (state) => signals.add(state.deletedReportId),
      );

      bloc.add(const FeedbackHistoryRequested());
      await Future<void>.delayed(const Duration(milliseconds: 40));
      stubLoad([testEntry(id: 'b')]);
      bloc.add(const FeedbackHistoryEntryDeleted('a'));
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(signals.where((id) => id == 'a'), hasLength(1));
      expect(bloc.state.entries.map((e) => e.id), ['b']);
      expect(bloc.state.deletingReportId, isNull);

      await subscription.cancel();
      await bloc.close();
    });

    blocTest<FeedbackHistoryBloc, FeedbackHistoryState>(
      'keeps the report in the list when the delete fails',
      build: () {
        stubLoad([testEntry(id: 'a')]);
        when(() => deleteEntry('a')).thenAnswer(
          (_) async => const Result.failure(
            DatabaseFailure('That report could not be deleted.'),
          ),
        );
        return build();
      },
      act: (bloc) async {
        bloc.add(const FeedbackHistoryRequested());
        await Future<void>.delayed(const Duration(milliseconds: 40));
        bloc.add(const FeedbackHistoryEntryDeleted('a'));
      },
      wait: const Duration(milliseconds: 200),
      verify: (bloc) {
        expect(bloc.state.failure, isA<DatabaseFailure>());
        expect(bloc.state.entries.map((e) => e.id), ['a']);
        expect(bloc.state.deletedReportId, isNull);
      },
    );

    blocTest<FeedbackHistoryBloc, FeedbackHistoryState>(
      'clears the one-shot notice when told to',
      build: () {
        stubLoad([testEntry(id: 'a')]);
        when(
          () => deleteEntry('a'),
        ).thenAnswer((_) async => const Result.success(null));
        return build();
      },
      act: (bloc) async {
        bloc.add(const FeedbackHistoryRequested());
        await Future<void>.delayed(const Duration(milliseconds: 40));
        bloc.add(const FeedbackHistoryEntryDeleted('a'));
        await Future<void>.delayed(const Duration(milliseconds: 40));
        bloc.add(const FeedbackHistoryNoticeCleared());
      },
      wait: const Duration(milliseconds: 200),
      verify: (bloc) {
        expect(bloc.state.deletedReportId, isNull);
        expect(bloc.state.failure, isNull);
      },
    );
  });
}
