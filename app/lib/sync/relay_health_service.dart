import 'dart:async';

import '../domain/relay_settings_repository.dart';
import 'nostr/relay_probe.dart';

/// Relatório agregado do teste de conectividade de todos os relays
/// configurados (SPEC §7.3). Retornado como valor único — nunca lançado como
/// exceção.
class RelayHealthReport {
  const RelayHealthReport({
    required this.total,
    required this.online,
    required this.offline,
    required this.totalDuration,
    required this.entries,
  });

  final int total;
  final int online;
  final int offline;
  final Duration totalDuration;
  final List<RelayHealthEntry> entries;

  bool get allOnline => offline == 0;
}

/// Resultado individual de um relay testado.
class RelayHealthEntry {
  const RelayHealthEntry({
    required this.url,
    required this.connection,
    this.info,
  });

  final String url;
  final RelayProbeResult connection;
  final RelayInfo? info;

  bool get isOnline => connection.status == RelayProbeStatus.ok;
}

/// Testa todos os relays configurados em lote — diferente do teste individual
/// na [RelaysScreen], que testa só um por vez. Útil para diagnóstico rápido
/// (scripts, CLI, integração).
///
/// Uso típico:
/// ```dart
/// final service = RelayHealthService(repository, probe);
/// final report = await service.testAll();
/// print('${report.online}/${report.total} relays respondem');
/// ```
class RelayHealthService {
  RelayHealthService(this._repository, this._probe);

  final RelaySettingsRepository _repository;
  final RelayProbe _probe;

  /// Testa **todos** os relays da lista em paralelo e agrega o resultado.
  /// Cada relay recebe [timeout] individual.
  Future<RelayHealthReport> testAll({
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final stopwatch = Stopwatch()..start();
    final urls = await _repository.watchRelays().first;

    final futures = urls.map((url) => _testOne(url, timeout));
    final entries = await Future.wait(futures);

    stopwatch.stop();
    final online = entries.where((e) => e.isOnline).length;

    return RelayHealthReport(
      total: entries.length,
      online: online,
      offline: entries.length - online,
      totalDuration: stopwatch.elapsed,
      entries: entries,
    );
  }

  Future<RelayHealthEntry> _testOne(String url, Duration timeout) async {
    final connection = await _probe.testConnection(url, timeout: timeout);
    final info = connection.status == RelayProbeStatus.ok
        ? await _probe.fetchInfo(url, timeout: timeout)
        : null;
    return RelayHealthEntry(url: url, connection: connection, info: info);
  }
}
