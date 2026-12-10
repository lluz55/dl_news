import 'package:dl_news/domain/rss/user_feed.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reddit', () {
    expect(FeedPresets.reddit('r/rust')!.url,
        'https://www.reddit.com/r/rust/.rss');
    expect(FeedPresets.reddit('/r/rust')!.title, 'r/rust');
    expect(FeedPresets.reddit('ru st'), isNull);
  });

  test('lobsters', () {
    expect(FeedPresets.lobsters()!.url, 'https://lobste.rs/rss');
    expect(FeedPresets.lobsters('rust')!.url, 'https://lobste.rs/t/rust.rss');
    expect(FeedPresets.lobsters('a/b'), isNull);
  });

  test('lemmy', () {
    expect(FeedPresets.lemmy('!linux@lemmy.ml')!.url,
        'https://lemmy.ml/feeds/c/linux.xml');
    expect(FeedPresets.lemmy('linux'), isNull);
  });

  test('mastodon perfil e hashtag', () {
    expect(FeedPresets.mastodon('@gargron@mastodon.social')!.url,
        'https://mastodon.social/@gargron.rss');
    expect(FeedPresets.mastodon('#flutter@fosstodon.org')!.url,
        'https://fosstodon.org/tags/flutter.rss');
    expect(FeedPresets.mastodon('gargron'), isNull);
  });

  test('youtube e podcast', () {
    const id = 'UCBJycsmduvYEL83R_U4JriQ';
    expect(FeedPresets.youtube('https://www.youtube.com/channel/$id')!.url,
        'https://www.youtube.com/feeds/videos.xml?channel_id=$id');
    expect(FeedPresets.youtube('@canal'), isNull);
    expect(
        FeedPresets.podcast('https://x.com/feed.xml')!.kind, FeedKind.podcast);
    expect(FeedPresets.podcast('ftp://x'), isNull);
  });

  test('detectKind', () {
    expect(FeedPresets.detectKind('https://old.reddit.com/r/a/.rss'),
        FeedKind.reddit);
    expect(FeedPresets.detectKind('https://lemmy.ml/feeds/c/x.xml'),
        FeedKind.lemmy);
    expect(FeedPresets.detectKind('https://m.s/@u.rss'), FeedKind.mastodon);
    expect(FeedPresets.detectKind('https://a.com/feed'), FeedKind.rss);
  });
}
