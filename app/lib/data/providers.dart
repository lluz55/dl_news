import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/feed_source_settings.dart';
import '../domain/reader_settings.dart';
import '../domain/relay_settings_repository.dart';
import '../domain/theme_settings.dart';
import 'local/app_database.dart';
import 'local/feed_source_local_repository.dart';
import 'local/reader_settings_local_repository.dart';
import 'local/relay_settings_local_repository.dart';
import 'local/theme_settings_local_repository.dart';

/// Sobrescrito em `main.dart` com a instância já aberta (SPEC: abrir o
/// banco é assíncrono e acontece antes de `runApp`, para a UI já nascer
/// com dados locais disponíveis — sem tela de loading no caminho feliz).
final appDatabaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError(
    'appDatabaseProvider deve ser sobrescrito em main()',
  ),
);

final relaySettingsRepositoryProvider = Provider<RelaySettingsRepository>(
  (ref) => RelaySettingsLocalRepository(ref.watch(appDatabaseProvider)),
);

final relaysProvider = StreamProvider<List<String>>(
  (ref) => ref.watch(relaySettingsRepositoryProvider).watchRelays(),
);

final themeSettingsRepositoryProvider = Provider<ThemeSettingsRepository>(
  (ref) => ThemeSettingsLocalRepository(ref.watch(appDatabaseProvider)),
);

final themeSettingsProvider = StreamProvider<ThemeSettings>(
  (ref) => ref.watch(themeSettingsRepositoryProvider).watchThemeSettings(),
);

final feedSourceRepositoryProvider = Provider<FeedSourceRepository>(
  (ref) => FeedSourceLocalRepository(ref.watch(appDatabaseProvider)),
);

final feedSourceSettingsProvider = StreamProvider<FeedSourceSettings>(
  (ref) => ref.watch(feedSourceRepositoryProvider).watchSettings(),
);

final readerSettingsRepositoryProvider = Provider<ReaderSettingsRepository>(
  (ref) => ReaderSettingsLocalRepository(ref.watch(appDatabaseProvider)),
);

final readerSettingsProvider = StreamProvider<ReaderSettings>(
  (ref) => ref.watch(readerSettingsRepositoryProvider).watchReaderSettings(),
);
