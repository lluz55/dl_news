import 'package:dl_news/data/local/local_index_database.dart';
import 'package:dl_news/data/local/read_events_repository.dart';
import 'package:dl_news/domain/search/search_hit.dart';
import 'package:dl_news/domain/stats/reading_stats.dart';
import 'package:flutter_test/flutter_test.dart';

ReadEvent ev(DateTime at, int secs,
        {String label = 'G1',
        SearchSource s = SearchSource.rss,
        String id = 'a'}) =>
    ReadEvent(
        source: s,
        itemId: id,
        label: label,
        startedAt: at,
        duration: Duration(seconds: secs));

void main() {
  final now = DateTime(2026, 12, 9, 12);

  test('totais por janela e por fonte', () {
    final s = ReadingSummary.compute([
      ev(now, 60),
      ev(now.subtract(const Duration(days: 3)), 120, id: 'b'),
      ev(now.subtract(const Duration(days: 20)), 300,
          s: SearchSource.hn, label: 'HN', id: 'c'),
      ev(now.subtract(const Duration(days: 40)), 999, id: 'd'),
    ], now);
    expect(s.today, const Duration(seconds: 60));
    expect(s.last7Days, const Duration(seconds: 180));
    expect(s.last30Days, const Duration(seconds: 480));
    expect(s.itemsRead30Days, 3);
    expect(s.bySource[SearchSource.hn], const Duration(seconds: 300));
    expect(s.byLabel.first.label, 'HN');
  });

  test('streak conta dias consecutivos, aceitando hoje vazio', () {
    DateTime d(int back) => now.subtract(Duration(days: back));
    expect(
        ReadingSummary.compute(
                [ev(d(0), 5), ev(d(1), 5), ev(d(2), 5), ev(d(4), 5)], now)
            .streakDays,
        3);
    expect(
        ReadingSummary.compute([ev(d(1), 5), ev(d(2), 5)], now).streakDays, 2);
    expect(ReadingSummary.compute([ev(d(3), 5)], now).streakDays, 0);
  });

  test('repositório grava, lê em ordem e limpa', () async {
    final db = await LocalIndexDatabase.openInMemory();
    final repo = ReadEventsRepository(db);
    await repo.record(ev(now, 10));
    await repo.record(ev(now.subtract(const Duration(hours: 1)), 20, id: 'z'));
    final all = await repo.all();
    expect(all.map((e) => e.itemId), ['z', 'a']);
    await repo.clear();
    expect(await repo.all(), isEmpty);
    await db.close();
  });
}
