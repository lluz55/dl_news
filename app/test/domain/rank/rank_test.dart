import 'package:dl_news/domain/rank/rank_model.dart';
import 'package:dl_news/domain/tags/auto_tags.dart';
import 'package:flutter_test/flutter_test.dart';

({Set<String> features, bool positive}) ex(
        String title, String src, bool pos) =>
    (features: rankFeatures(title, src), positive: pos);

void main() {
  test('tokens: normaliza e descarta stopwords/curtas', () {
    expect(titleTokens('O novo Chip da Apple é rápido!'),
        ['novo', 'chip', 'apple', 'rapido']);
  });

  test('sem exemplos suficientes o modelo é neutro (50)', () {
    final m = RankModel.train([ex('rust compiler', 'hn', true)]);
    expect(m.isTrained, isFalse);
    expect(m.score(rankFeatures('rust', 'hn')), 50);
  });

  test('aprende assuntos e fontes preferidos', () {
    final m = RankModel.train([
      for (final t in [
        'rust compiler faster',
        'rust async runtime',
        'rust borrow checker',
        'rust crates release'
      ])
        ex(t, 'hn', true),
      for (final t in [
        'celebridade fofoca novela',
        'futebol resultado rodada',
        'novela capitulo final',
        'celebridade casamento'
      ])
        ex(t, 'tabloide', false),
    ]);
    expect(m.isTrained, isTrue);
    final liked = m.score(rankFeatures('rust new release', 'hn'));
    final disliked = m.score(rankFeatures('novela celebridade', 'tabloide'));
    expect(liked, greaterThan(70));
    expect(disliked, lessThan(30));
  });

  test('combineScores', () {
    expect(combineScores(local: 40), 40);
    expect(combineScores(local: 50, llm: 100), 80);
  });

  group('autoTags', () {
    test('prefere termos raros e do título', () {
      final df = {'brasil': 90, 'governo': 80, 'quantum': 1};
      final tags = autoTags(
        'Governo anuncia computador quantum no Brasil',
        'O governo brasileiro anunciou o primeiro computador quantum',
        df: df,
        docCount: 100,
      );
      expect(tags.first, anyOf('quantum', 'computador'));
      expect(tags, contains('quantum'));
      expect(tags, isNot(contains('brasil')));
      expect(tags.length, lessThanOrEqualTo(3));
    });

    test('ignora números e termos curtos', () {
      expect(autoTags('2026 ia', null, df: {}, docCount: 0), isEmpty);
    });
  });
}
