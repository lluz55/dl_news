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

class FeedSourceSettings {
  const FeedSourceSettings({
    required this.feedSource,
    required this.onboardingCompleted,
  });

  static const defaults = FeedSourceSettings(
    feedSource: FeedSource.hn,
    onboardingCompleted: false,
  );

  final FeedSource feedSource;
  final bool onboardingCompleted;

  FeedSourceSettings copyWith({
    FeedSource? feedSource,
    bool? onboardingCompleted,
  }) =>
      FeedSourceSettings(
        feedSource: feedSource ?? this.feedSource,
        onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      );
}

abstract class FeedSourceRepository {
  Stream<FeedSourceSettings> watchSettings();
  Future<void> setFeedSource(FeedSource source);
  Future<void> completeOnboarding();
}
