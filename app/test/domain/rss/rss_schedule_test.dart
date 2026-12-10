import 'package:dl_news/domain/rss/rss_schedule.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const schedule = RssSchedule(morningMinutes: 7 * 60, eveningMinutes: 19 * 60);

  test('próximo horário: manhã, noite e manhã do dia seguinte', () {
    expect(schedule.nextSlotAfter(DateTime(2026, 1, 1, 6)),
        DateTime(2026, 1, 1, 7));
    expect(schedule.nextSlotAfter(DateTime(2026, 1, 1, 7)),
        DateTime(2026, 1, 1, 19));
    expect(schedule.nextSlotAfter(DateTime(2026, 1, 1, 20)),
        DateTime(2026, 1, 2, 7));
  });

  test('último horário passado: antes da manhã é a noite anterior', () {
    expect(schedule.lastSlotAtOrBefore(DateTime(2026, 1, 1, 6)),
        DateTime(2025, 12, 31, 19));
    expect(schedule.lastSlotAtOrBefore(DateTime(2026, 1, 1, 12)),
        DateTime(2026, 1, 1, 7));
  });

  test('isDue: nunca agregou ou perdeu um horário', () {
    expect(schedule.isDue(DateTime(2026, 1, 1, 12)), isTrue);
    final fresh = schedule.copyWith(lastAggregation: DateTime(2026, 1, 1, 8));
    expect(fresh.isDue(DateTime(2026, 1, 1, 12)), isFalse);
    expect(fresh.isDue(DateTime(2026, 1, 1, 19, 1)), isTrue);
  });

  test('horários iguais não quebram a agenda', () {
    const same = RssSchedule(morningMinutes: 480, eveningMinutes: 480);
    expect(
        same.nextSlotAfter(DateTime(2026, 1, 1, 9)), DateTime(2026, 1, 2, 8));
  });
}
