import '../search/search_hit.dart';

/// Um evento de leitura (tempo numa tela de detalhe). Só local: nunca
/// sincroniza nem sai do dispositivo (sem telemetria).
class ReadEvent {
  const ReadEvent({
    required this.source,
    required this.itemId,
    required this.label,
    required this.startedAt,
    required this.duration,
  });

  final SearchSource source;
  final String itemId;

  /// Rótulo da fonte para agrupar (nome do feed RSS, "Hacker News"…).
  final String label;
  final DateTime startedAt;
  final Duration duration;
}

class LabelTotal {
  const LabelTotal(this.label, this.total, this.count);

  final String label;
  final Duration total;
  final int count;
}

class ReadingSummary {
  const ReadingSummary({
    required this.today,
    required this.last7Days,
    required this.last30Days,
    required this.itemsRead30Days,
    required this.streakDays,
    required this.bySource,
    required this.byLabel,
  });

  static const empty = ReadingSummary(
    today: Duration.zero,
    last7Days: Duration.zero,
    last30Days: Duration.zero,
    itemsRead30Days: 0,
    streakDays: 0,
    bySource: {},
    byLabel: [],
  );

  final Duration today;
  final Duration last7Days;
  final Duration last30Days;
  final int itemsRead30Days;

  /// Dias consecutivos (terminando hoje, ou ontem se hoje ainda não leu)
  /// com ao menos um evento.
  final int streakDays;
  final Map<SearchSource, Duration> bySource;
  final List<LabelTotal> byLabel;

  bool get isEmpty => last30Days == Duration.zero && itemsRead30Days == 0;

  /// Agrega [events] relativo a [now] (dias no fuso local). Puro/testável.
  static ReadingSummary compute(List<ReadEvent> events, DateTime now) {
    DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
    final today = day(now);
    var tToday = Duration.zero, t7 = Duration.zero, t30 = Duration.zero;
    final items = <String>{};
    final bySource = <SearchSource, Duration>{};
    final labels = <String, (Duration, Set<String>)>{};
    final days = <DateTime>{};
    for (final e in events) {
      final d = day(e.startedAt.toLocal());
      days.add(d);
      final age = today.difference(d).inDays;
      if (age < 0 || age >= 30) continue;
      t30 += e.duration;
      items.add('${e.source.name}|${e.itemId}');
      bySource[e.source] = (bySource[e.source] ?? Duration.zero) + e.duration;
      final cur = labels[e.label] ?? (Duration.zero, <String>{});
      labels[e.label] = (cur.$1 + e.duration, cur.$2..add(e.itemId));
      if (age < 7) t7 += e.duration;
      if (age == 0) tToday += e.duration;
    }
    var streak = 0;
    var cursor =
        days.contains(today) ? today : today.subtract(const Duration(days: 1));
    while (days.contains(cursor)) {
      streak++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }
    final byLabel = [
      for (final e in labels.entries)
        LabelTotal(e.key, e.value.$1, e.value.$2.length),
    ]..sort((a, b) => b.total.compareTo(a.total));
    return ReadingSummary(
      today: tToday,
      last7Days: t7,
      last30Days: t30,
      itemsRead30Days: items.length,
      streakDays: streak,
      bySource: bySource,
      byLabel: byLabel.take(8).toList(growable: false),
    );
  }
}
