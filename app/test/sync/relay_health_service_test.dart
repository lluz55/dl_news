import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/domain/relay_settings_repository.dart';
import 'package:dl_news/sync/nostr/relay_probe.dart';
import 'package:dl_news/sync/relay_health_service.dart';

class _FakeRelayRepository implements RelaySettingsRepository {
  _FakeRelayRepository(this.relays);

  final List<String> relays;

  @override
  Stream<List<String>> watchRelays() => Stream.value(relays);

  @override
  Future<void> setRelays(List<String> urls) async {}
}

class _StubProbe extends RelayProbe {
  _StubProbe(this.results);

  final Map<String, RelayProbeResult> results;

  @override
  Future<RelayProbeResult> testConnection(
    String url, {
    Duration timeout = const Duration(seconds: 5),
  }) async =>
      results[url] ??
      const RelayProbeResult.error('URL não configurada no stub');

  @override
  Future<RelayInfo?> fetchInfo(
    String url, {
    Duration timeout = const Duration(seconds: 5),
  }) async =>
      null;
}

class _StubProbeWithCounter extends RelayProbe {
  _StubProbeWithCounter({required this.results, this.info});

  final Map<String, RelayProbeResult> results;
  final RelayInfo? info;
  int fetchInfoCalls = 0;

  @override
  Future<RelayProbeResult> testConnection(
    String url, {
    Duration timeout = const Duration(seconds: 5),
  }) async =>
      results[url] ??
      const RelayProbeResult.error('URL não configurada no stub');

  @override
  Future<RelayInfo?> fetchInfo(
    String url, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    fetchInfoCalls++;
    return info;
  }
}

void main() {
  group('RelayHealthService', () {
    test('todos online -> allOnline true, online == total', () async {
      final repository = _FakeRelayRepository([
        'wss://relay1.example.com',
        'wss://relay2.example.com',
      ]);
      final probe = _StubProbe({
        'wss://relay1.example.com':
            const RelayProbeResult.ok(Duration(milliseconds: 42)),
        'wss://relay2.example.com':
            const RelayProbeResult.ok(Duration(milliseconds: 87)),
      });

      final service = RelayHealthService(repository, probe);
      final report = await service.testAll();

      expect(report.total, 2);
      expect(report.online, 2);
      expect(report.offline, 0);
      expect(report.allOnline, isTrue);
      expect(report.entries, hasLength(2));
      expect(report.entries.every((e) => e.isOnline), isTrue);
    });

    test('alguns offline -> allOnline false, offline contado', () async {
      final repository = _FakeRelayRepository([
        'wss://relay1.example.com',
        'wss://relay2.example.com',
        'wss://relay3.example.com',
      ]);
      final probe = _StubProbe({
        'wss://relay1.example.com':
            const RelayProbeResult.ok(Duration(milliseconds: 30)),
        'wss://relay2.example.com':
            const RelayProbeResult.error('connection refused'),
        'wss://relay3.example.com':
            const RelayProbeResult.ok(Duration(milliseconds: 55)),
      });

      final service = RelayHealthService(repository, probe);
      final report = await service.testAll();

      expect(report.total, 3);
      expect(report.online, 2);
      expect(report.offline, 1);
      expect(report.allOnline, isFalse);
      expect(
        report.entries
            .firstWhere((e) => e.url == 'wss://relay2.example.com')
            .isOnline,
        isFalse,
      );
    });

    test('lista vazia -> total 0, allOnline true (vacuamente)', () async {
      final repository = _FakeRelayRepository([]);
      final probe = _StubProbe({});

      final service = RelayHealthService(repository, probe);
      final report = await service.testAll();

      expect(report.total, 0);
      expect(report.online, 0);
      expect(report.offline, 0);
      expect(report.allOnline, isTrue);
      expect(report.entries, isEmpty);
    });

    test('fetchInfo é chamado só para relays online', () async {
      final repository = _FakeRelayRepository([
        'wss://relay1.example.com',
        'wss://relay2.example.com',
      ]);
      const testInfo = RelayInfo(name: 'Test Relay');
      final probeSpy = _StubProbeWithCounter(
        results: {
          'wss://relay1.example.com':
              const RelayProbeResult.ok(Duration(milliseconds: 20)),
          'wss://relay2.example.com': const RelayProbeResult.error('timeout'),
        },
        info: testInfo,
      );

      final service = RelayHealthService(repository, probeSpy);
      final report = await service.testAll();

      expect(probeSpy.fetchInfoCalls, 1);
      expect(
        report.entries
            .firstWhere((e) => e.url == 'wss://relay1.example.com')
            .info,
        testInfo,
      );
      expect(
        report.entries
            .firstWhere((e) => e.url == 'wss://relay2.example.com')
            .info,
        isNull,
      );
    });

    test('totalDuration reflete o tempo total do lote', () async {
      final repository = _FakeRelayRepository([
        'wss://relay1.example.com',
      ]);
      final probe = _StubProbe({
        'wss://relay1.example.com':
            const RelayProbeResult.ok(Duration(milliseconds: 50)),
      });

      final service = RelayHealthService(repository, probe);
      final report = await service.testAll();

      expect(report.totalDuration, isA<Duration>());
      expect(
        report.totalDuration.inMilliseconds,
        greaterThanOrEqualTo(0),
      );
    });
  });
}
