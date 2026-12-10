import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/local/offline_assets_repository.dart';
import '../../data/local/offline_settings_local_repository.dart';
import '../../data/providers.dart';
import '../../data/remote/connectivity_network_policy.dart';
import '../rss/rss_providers.dart';
import '../search/search_providers.dart';
import 'offline_cache.dart';
import 'offline_settings.dart';

final offlineSettingsRepositoryProvider = Provider<OfflineSettingsRepository>(
  (ref) => OfflineSettingsLocalRepository(ref.watch(appDatabaseProvider)),
);

final offlineSettingsProvider = StreamProvider<OfflineSettings>(
  (ref) => ref.watch(offlineSettingsRepositoryProvider).watchSettings(),
);

final networkPolicyProvider =
    Provider<NetworkPolicy>((ref) => ConnectivityNetworkPolicy());

final offlineAssetsRepositoryProvider =
    Provider<OfflineAssetsRepository?>((ref) {
  final index = ref.watch(localIndexDatabaseProvider);
  return index == null ? null : OfflineAssetsRepository(index);
});

/// Cache offline; `null` na Web (sem disco/índice local) — lá o texto
/// continua sendo guardado por `rssArticleContentProvider`.
final offlineCacheProvider = Provider<OfflineCache?>((ref) {
  final assets = ref.watch(offlineAssetsRepositoryProvider);
  if (assets == null || kIsWeb) return null;
  final articles = ref.watch(rssArticleRepositoryProvider);
  final client = ref.watch(rssApiClientProvider);
  return OfflineCache(
    assets: assets,
    fetchHtml: client.fetch,
    fetchBytes: client.fetchBytes,
    directory: () async => Directory(
      p.join((await getApplicationSupportDirectory()).path, 'offline'),
    ),
    network: ref.watch(networkPolicyProvider),
    settings: () => ref.read(offlineSettingsProvider.future),
    setContent: articles.setContent,
    savedItems: () => articles.watchSaved().first,
  );
});

/// Caminhos das imagens em cache de uma matéria (leitura offline).
final offlineImagesProvider =
    FutureProvider.autoDispose.family<List<String>, String>((ref, id) async {
  final assets = ref.watch(offlineAssetsRepositoryProvider);
  if (assets == null) return const [];
  return [
    for (final a in await assets.forArticle(id))
      if (await File(a.path).exists()) a.path,
  ];
});

/// Bytes em uso pelo cache de imagens (tela de configurações).
final offlineUsageProvider = FutureProvider.autoDispose<int>((ref) async =>
    await ref.watch(offlineAssetsRepositoryProvider)?.totalBytes() ?? 0);
