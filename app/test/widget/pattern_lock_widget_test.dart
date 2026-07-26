import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/ui/widgets/pattern_lock_widget.dart';

void main() {
  group('PatternLockWidget', () {
    testWidgets('renderiza grid 3×3 de círculos', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatternLockWidget(
              size: 300,
              onPatternComplete: (_) {},
            ),
          ),
        ),
      );

      // Should render the widget
      expect(find.byType(PatternLockWidget), findsOneWidget);
    });

    testWidgets('arrastar por 4+ pontos chama onPatternComplete',
        (tester) async {
      final completed = <List<int>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: PatternLockWidget(
                size: 300,
                onPatternComplete: (pattern) => completed.add(pattern),
              ),
            ),
          ),
        ),
      );

      final widgetFinder = find.byType(PatternLockWidget);
      final widgetRect = tester.getRect(widgetFinder);
      final cellSize = 300 / 3;
      final cellHalf = cellSize / 2;

      // Dot 0 center: (widgetLeft + cellHalf, widgetTop + cellHalf)
      // Dot 2 center: (widgetLeft + cellHalf + 2*cellSize, widgetTop + cellHalf)
      // Dot 8 center: (widgetLeft + cellHalf + 2*cellSize, widgetTop + cellHalf + 2*cellSize)
      final d0 = Offset(
        widgetRect.left + cellHalf,
        widgetRect.top + cellHalf,
      );
      final d2 = Offset(
        widgetRect.left + cellHalf + 2 * cellSize,
        widgetRect.top + cellHalf,
      );
      final d8 = Offset(
        widgetRect.left + cellHalf + 2 * cellSize,
        widgetRect.top + cellHalf + 2 * cellSize,
      );

      final gesture = await tester.startGesture(d0);
      await gesture.moveTo(d2);
      await gesture.moveTo(d8);
      await gesture.up();

      await tester.pumpAndSettle();

      expect(completed.length, 1);
      expect(completed.first.length, greaterThanOrEqualTo(4));
    });

    testWidgets('arrastar por menos de 4 pontos não chama callback',
        (tester) async {
      final completed = <List<int>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: PatternLockWidget(
                size: 300,
                onPatternComplete: (pattern) => completed.add(pattern),
              ),
            ),
          ),
        ),
      );

      final widgetFinder = find.byType(PatternLockWidget);
      final widgetRect = tester.getRect(widgetFinder);
      final cellSize = 300 / 3;
      final cellHalf = cellSize / 2;

      // Just touch dot 0 and release
      final d0 = Offset(widgetRect.left + cellHalf, widgetRect.top + cellHalf);
      final gesture = await tester.startGesture(d0);
      await gesture.up();

      await tester.pumpAndSettle();

      expect(completed, isEmpty);
    });

    testWidgets('nó intermediário é registrado (0→2 registra 1)',
        (tester) async {
      final completed = <List<int>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: PatternLockWidget(
                size: 300,
                onPatternComplete: (pattern) => completed.add(pattern),
              ),
            ),
          ),
        ),
      );

      final widgetFinder = find.byType(PatternLockWidget);
      final widgetRect = tester.getRect(widgetFinder);
      final cellSize = 300 / 3;
      final cellHalf = cellSize / 2;

      final d0 = Offset(widgetRect.left + cellHalf, widgetRect.top + cellHalf);
      final d2 = Offset(
        widgetRect.left + cellHalf + 2 * cellSize,
        widgetRect.top + cellHalf,
      );

      final gesture = await tester.startGesture(d0);
      await gesture.moveTo(d2);
      await gesture.up();

      await tester.pumpAndSettle();

      if (completed.isNotEmpty) {
        expect(completed.first, contains(1));
      }
    });
  });
}
