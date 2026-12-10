import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/data/local/feed_rules_local_repository.dart';
import 'package:dl_news/domain/rules/feed_rule.dart';
import 'package:dl_news/domain/search/search_hit.dart';
import 'package:flutter_test/flutter_test.dart';

FeedRule r(FeedRuleKind k, String p, {SearchSource? s, bool on = true}) =>
    FeedRule(id: '$k$p$s', kind: k, pattern: p, source: s, enabled: on);

void main() {
  group('FeedRuleEngine', () {
    test('mute ignora acento e caixa', () {
      final v = FeedRuleEngine.evaluate(
        [r(FeedRuleKind.mute, 'POLÍTICA')],
        source: SearchSource.rss,
        title: 'Notícias de politica local',
      );
      expect(v.muted, isTrue);
    });

    test('regra por fonte e desabilitada não se aplicam', () {
      final rules = [
        r(FeedRuleKind.mute, 'x', s: SearchSource.hn),
        r(FeedRuleKind.mute, 'y', on: false),
      ];
      expect(
        FeedRuleEngine.evaluate(rules, source: SearchSource.rss, title: 'x y')
            .muted,
        isFalse,
      );
    });

    test('minScore silencia abaixo; sem score não se aplica', () {
      final rules = [r(FeedRuleKind.minScore, '50')];
      expect(
        FeedRuleEngine.evaluate(rules,
                source: SearchSource.hn, title: 't', score: 10)
            .muted,
        isTrue,
      );
      expect(
        FeedRuleEngine.evaluate(rules,
                source: SearchSource.hn, title: 't', score: 80)
            .muted,
        isFalse,
      );
      expect(
        FeedRuleEngine.evaluate(rules, source: SearchSource.rss, title: 't')
            .muted,
        isFalse,
      );
    });

    test('apply remove silenciados e põe destacados primeiro', () {
      final out = FeedRuleEngine.apply(
        ['a spam', 'b rust', 'c', 'd rust'],
        [r(FeedRuleKind.mute, 'spam'), r(FeedRuleKind.highlight, 'rust')],
        source: SearchSource.rss,
        title: (s) => s,
      );
      expect(out, ['b rust', 'd rust', 'c']);
    });
  });

  group('FeedRulesLocalRepository', () {
    late AppDatabase db;
    late FeedRulesLocalRepository repo;
    setUp(() async {
      db = await AppDatabase.openInMemory();
      repo = FeedRulesLocalRepository(db);
    });
    tearDown(() => db.close());

    test('upsert, toggle e delete', () async {
      await repo.upsert(r(FeedRuleKind.mute, 'x', s: SearchSource.rss));
      var rules = await repo.watchRules().first;
      expect(rules.single.source, SearchSource.rss);
      expect(rules.single.enabled, isTrue);
      await repo.setEnabled(rules.single.id, false);
      rules = await repo.watchRules().first;
      expect(rules.single.enabled, isFalse);
      await repo.delete(rules.single.id);
      expect(await repo.watchRules().first, isEmpty);
    });
  });
}
