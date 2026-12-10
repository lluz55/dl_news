import 'dart:io';

import 'package:dl_news/data/local/local_index_database.dart';
import 'package:dl_news/data/local/offline_assets_repository.dart';
import 'package:dl_news/domain/offline/offline_cache.dart';
import 'package:dl_news/domain/offline/offline_settings.dart';
import 'package:dl_news/domain/rss/rss_category.dart';
import 'package:dl_news/domain/rss/rss_item.dart';
import 'package:flutter_test/flutter_test.dart';

class _Net implements NetworkPolicy {
  _Net(this.allowed);
  bool allowed;
  @override
  Future<bool> canPrefetch({required bool unmeteredOnly}) async => allowed;
}

String _html(List<String> imgs) {
  final p = 'Parágrafo longo o bastante para valer como texto da matéria, '
          'com mais de quarenta caracteres e vários detalhes. ' *
      2;
  return '<article>${imgs.map((i) => '<img src="$i" width="600">').join()}'
      '<p>$p</p><p>$p</p><p>$p</p><p>$p</p></article>';
}

RssItem _item(String link, {String? content, bool saved = true}) => RssItem(
      category: RssCategory.brasil,
      sourceName: 'F',
      title: 't $link',
      link: link,
      publishedAt: null,
      content: content,
      saved: saved,
    );

void main() {
  late LocalIndexDatabase db;
  late OfflineAssetsRepository assets;
  late Directory tmp;
  late _Net net;
  late Map<String, String> contents;
  var settings = OfflineSettings.defaults;
  late List<RssItem> saved;
  final fetched = <String>[];

  OfflineCache build() => OfflineCache(
        assets: assets,
        fetchHtml: (url) async => _html(['/a.jpg', '/b.png']),
        fetchBytes: (url) async {
          fetched.add(url);
          return List.filled(1000, 1);
        },
        directory: () async => tmp,
        network: net,
        settings: () async => settings,
        setContent: (id, c) async => contents[id] = c,
        savedItems: () async => saved,
      );

  setUp(() async {
    db = await LocalIndexDatabase.openInMemory();
    assets = OfflineAssetsRepository(db);
    tmp = await Directory.systemTemp.createTemp('offline_test');
    net = _Net(true);
    contents = {};
    settings = OfflineSettings.defaults;
    saved = [];
    fetched.clear();
  });
  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  test('cacheArticle grava texto e baixa imagens no disco', () async {
    await build().cacheArticle(_item('https://x.com/n/1'));
    expect(contents['https://x.com/n/1'], contains('Parágrafo longo'));
    final a = await assets.forArticle('https://x.com/n/1');
    expect(a.length, 2);
    expect(File(a.first.path).existsSync(), isTrue);
    expect(await assets.totalBytes(), 2000);
  });

  test('rede medida: só texto; prefetchSaved completa depois', () async {
    net.allowed = false;
    final item = _item('https://x.com/n/2');
    saved = [item];
    final cache = build();
    await cache.cacheArticle(item);
    expect(contents.containsKey(item.id), isTrue);
    expect(await assets.forArticle(item.id), isEmpty);

    net.allowed = true;
    saved = [_item(item.id, content: contents[item.id])];
    await cache.prefetchSaved();
    expect((await assets.forArticle(item.id)).length, 2);
  });

  test('prefetchSaved não faz nada sem rede permitida', () async {
    net.allowed = false;
    saved = [_item('https://x.com/n/3')];
    await build().prefetchSaved();
    expect(fetched, isEmpty);
  });

  test('enforceBudget remove as mais antigas e poupa a protegida', () async {
    final cache = build();
    for (final id in ['a', 'b', 'c']) {
      final f = File('${tmp.path}/$id.jpg')
        ..writeAsBytesSync(List.filled(500, 0));
      await assets.add(OfflineAsset(
        articleId: id,
        url: 'u$id',
        path: f.path,
        bytes: 500,
        createdAt: DateTime(2026, 1, 1, 0, 0, id.codeUnitAt(0)),
      ));
    }
    await cache.enforceBudget(600, protectedId: 'c');
    expect(await assets.cachedArticleIds(), {'c'});
    expect(File('${tmp.path}/a.jpg').existsSync(), isFalse);
    expect(File('${tmp.path}/c.jpg').existsSync(), isTrue);
  });

  test('clearImages apaga arquivos e linhas', () async {
    await build().cacheArticle(_item('https://x.com/n/4'));
    await build().clearImages();
    expect(await assets.totalBytes(), 0);
    expect(tmp.listSync(), isEmpty);
  });
}
