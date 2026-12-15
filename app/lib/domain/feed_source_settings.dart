enum FeedSource { hn, tabnews, rss }

extension FeedSourceExtension on FeedSource {
  String get dbValue => name;

  static FeedSource fromDb(String value) {
    return FeedSource.values.firstWhere(
      (s) => s.name == value,
      orElse: () => FeedSource.hn,
    );
  }
}

enum FeedViewMode { list, cards }

extension FeedViewModeExtension on FeedViewMode {
  String get dbValue => name;

  static FeedViewMode fromDb(String value) {
    return FeedViewMode.values.firstWhere(
      (m) => m.name == value,
      orElse: () => FeedViewMode.list,
    );
  }
}

class FeedSourceSettings {
  const FeedSourceSettings({
    required this.feedSource,
    required this.onboardingCompleted,
    this.viewMode = FeedViewMode.list,
  });

  static const defaults = FeedSourceSettings(
    feedSource: FeedSource.hn,
    onboardingCompleted: false,
    viewMode: FeedViewMode.list,
  );

  final FeedSource feedSource;
  final bool onboardingCompleted;
  final FeedViewMode viewMode;

  FeedSourceSettings copyWith({
    FeedSource? feedSource,
    bool? onboardingCompleted,
    FeedViewMode? viewMode,
  }) =>
      FeedSourceSettings(
        feedSource: feedSource ?? this.feedSource,
        onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
        viewMode: viewMode ?? this.viewMode,
      );
}

abstract class FeedSourceRepository {
  Stream<FeedSourceSettings> watchSettings();
  Future<void> setFeedSource(FeedSource source);
  Future<void> completeOnboarding();
  Future<void> setViewMode(FeedViewMode mode);
}
