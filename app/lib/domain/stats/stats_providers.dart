import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/read_events_repository.dart';
import '../search/search_providers.dart';
import 'reading_stats.dart';

final readEventsRepositoryProvider = Provider<ReadEventsRepository?>((ref) {
  final index = ref.watch(localIndexDatabaseProvider);
  return index == null ? null : ReadEventsRepository(index);
});

/// Eventos com duração menor que isto são ignorados (abertura acidental).
const minReadDuration = Duration(seconds: 3);

/// Registra leitura sem nunca quebrar a UI (estatística é conveniência).
Future<void> recordRead(ReadEventsRepository? repo, ReadEvent e) async {
  if (repo == null || e.duration < minReadDuration) return;
  try {
    await repo.record(e);
  } catch (_) {}
}

/// Resumo das estatísticas; recalculado ao invalidar (ao abrir a tela).
final readingSummaryProvider =
    FutureProvider.autoDispose<ReadingSummary>((ref) async {
  final repo = ref.watch(readEventsRepositoryProvider);
  if (repo == null) return ReadingSummary.empty;
  return ReadingSummary.compute(await repo.all(), DateTime.now());
});
