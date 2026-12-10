/// Agenda da agregação RSS: dois horários diários (manhã e noite), em
/// minutos desde a meia-noite no fuso local. Ajustável nas configurações.
///
/// A agregação roda quando o app está aberto (timer até o próximo horário)
/// e, ao abrir/voltar ao app, recupera um horário perdido ([isDue]).
class RssSchedule {
  const RssSchedule({
    required this.morningMinutes,
    required this.eveningMinutes,
    this.lastAggregation,
  });

  static const defaultMorningMinutes = 7 * 60;
  static const defaultEveningMinutes = 19 * 60;

  static const defaults = RssSchedule(
    morningMinutes: defaultMorningMinutes,
    eveningMinutes: defaultEveningMinutes,
  );

  final int morningMinutes;
  final int eveningMinutes;

  /// Última agregação concluída; null = nunca agregou.
  final DateTime? lastAggregation;

  List<int> get _slots => ({morningMinutes, eveningMinutes}.toList()..sort());

  /// Horário agendado mais recente que já passou (em relação a [now]).
  DateTime lastSlotAtOrBefore(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    for (final m in _slots.reversed) {
      final slot = today.add(Duration(minutes: m));
      if (!slot.isAfter(now)) return slot;
    }
    final yesterday = today.subtract(const Duration(days: 1));
    return yesterday.add(Duration(minutes: _slots.last));
  }

  /// Próximo horário agendado estritamente depois de [now].
  DateTime nextSlotAfter(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    for (final m in _slots) {
      final slot = today.add(Duration(minutes: m));
      if (slot.isAfter(now)) return slot;
    }
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    return tomorrow.add(Duration(minutes: _slots.first));
  }

  /// Há agregação pendente: nunca agregou, ou a última é anterior ao
  /// horário agendado mais recente.
  bool isDue(DateTime now) {
    final last = lastAggregation;
    if (last == null) return true;
    return last.isBefore(lastSlotAtOrBefore(now));
  }

  RssSchedule copyWith({
    int? morningMinutes,
    int? eveningMinutes,
    DateTime? lastAggregation,
  }) =>
      RssSchedule(
        morningMinutes: morningMinutes ?? this.morningMinutes,
        eveningMinutes: eveningMinutes ?? this.eveningMinutes,
        lastAggregation: lastAggregation ?? this.lastAggregation,
      );
}

abstract class RssScheduleRepository {
  Stream<RssSchedule> watchSchedule();
  Future<void> setMorningMinutes(int minutes);
  Future<void> setEveningMinutes(int minutes);
  Future<void> setLastAggregation(DateTime time);
}
