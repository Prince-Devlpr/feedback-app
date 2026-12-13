import '../../core/utils/result.dart';
import '../../data/models/feedback_record.dart';
import '../entities/feedback_entry.dart';
import '../repositories/feedback_repository.dart';

/// Reads and prunes the collected reports.
class LoadFeedbackHistory {
  const LoadFeedbackHistory(this._repository);

  final FeedbackRepository _repository;

  Future<Result<List<FeedbackEntry>>> call({
    String? search,
    FeedbackSort sort = FeedbackSort.newestFirst,
    FeedbackFilter filter = FeedbackFilter.all,
  }) {
    return _repository.history(search: search, sort: sort, filter: filter);
  }
}

class DeleteFeedbackEntry {
  const DeleteFeedbackEntry(this._repository);

  final FeedbackRepository _repository;

  Future<Result<void>> call(String reportId) => _repository.delete(reportId);
}

class CountFeedbackEntries {
  const CountFeedbackEntries(this._repository);

  final FeedbackRepository _repository;

  Future<Result<int>> call() => _repository.count();
}

/// Removes the copies this app placed in the public `Download` folder.
///
/// Offered in Settings so the owner can undo the one intentional exposure of
/// collected media without losing any data.
class RemovePublicMediaCopies {
  const RemovePublicMediaCopies(this._repository);

  final FeedbackRepository _repository;

  Future<Result<int>> call() => _repository.removeAllPublicCopies();
}

class CleanUpOrphanedMedia {
  const CleanUpOrphanedMedia(this._repository);

  final FeedbackRepository _repository;

  Future<Result<int>> call() => _repository.cleanUpOrphanedMedia();
}
