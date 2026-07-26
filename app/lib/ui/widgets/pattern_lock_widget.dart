import 'package:flutter/material.dart';

class PatternLockWidget extends StatefulWidget {
  const PatternLockWidget({
    super.key,
    required this.onPatternComplete,
    this.size = 300,
    this.lineColor,
    this.dotFillColor,
    this.dotEmptyColor,
    this.correctColor,
    this.wrongColor,
    this.showError = false,
  });

  final ValueChanged<List<int>> onPatternComplete;
  final double size;
  final Color? lineColor;
  final Color? dotFillColor;
  final Color? dotEmptyColor;
  final Color? correctColor;
  final Color? wrongColor;
  final bool showError;

  @override
  State<PatternLockWidget> createState() => _PatternLockWidgetState();
}

class _PatternLockWidgetState extends State<PatternLockWidget> {
  final _path = <int>[];
  bool _isDrawing = false;

  static const _dotsPerRow = 3;
  static const _dotRadiusFraction = 0.12;
  static const _lineWidthFraction = 0.035;

  static final _intermediate = <int, Map<int, int?>>{
    0: {1: null, 3: null, 4: null, 2: 1, 6: 3, 8: 4},
    1: {0: null, 2: null, 4: null, 7: 4},
    2: {1: null, 5: null, 4: null, 0: 1, 8: 5, 6: 4},
    3: {0: null, 4: null, 6: null, 5: 4},
    4: {
      0: null,
      1: null,
      2: null,
      3: null,
      5: null,
      6: null,
      7: null,
      8: null,
    },
    5: {2: null, 4: null, 8: null, 3: 4},
    6: {3: null, 4: null, 7: null, 0: 3, 8: 7, 2: 4},
    7: {6: null, 4: null, 8: null, 1: 4},
    8: {5: null, 7: null, 4: null, 2: 5, 6: 7, 0: 4},
  };

  Offset _dotCenter(int index, double cellSize) {
    final row = index ~/ _dotsPerRow;
    final col = index % _dotsPerRow;
    return Offset(cellSize * (0.5 + col), cellSize * (0.5 + row));
  }

  int? _dotAt(Offset position, double cellSize, double dotRadius) {
    for (var i = 0; i < 9; i++) {
      final center = _dotCenter(i, cellSize);
      if ((position - center).distance <= dotRadius) return i;
    }
    return null;
  }

  void _handlePanStart(DragStartDetails details) {
    setState(() {
      _path.clear();
      _isDrawing = true;
      final cellSize = widget.size / _dotsPerRow;
      final dotRadius = cellSize * _dotRadiusFraction;
      final hit = _dotAt(details.localPosition, cellSize, dotRadius);
      if (hit != null) _path.add(hit);
    });
  }

  void _handlePanUpdate(DragUpdateDetails details) {
    if (!_isDrawing) return;
    final cellSize = widget.size / _dotsPerRow;
    final dotRadius = cellSize * _dotRadiusFraction;
    final hit = _dotAt(details.localPosition, cellSize, dotRadius);
    if (hit == null || hit == _path.last) return;
    if (_path.contains(hit)) return;

    final last = _path.last;
    final mid = _intermediate[last]?[hit];
    if (mid != null && !_path.contains(mid)) {
      _path.add(mid);
    }
    _path.add(hit);
    setState(() {});
  }

  void _handlePanEnd(DragEndDetails details) {
    _isDrawing = false;
    final unique = _path.toSet().length;
    if (unique >= 4) {
      widget.onPatternComplete(List.unmodifiable(_path));
    }
    setState(() {
      if (unique < 4) _path.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final lineColor = widget.lineColor ?? colorScheme.primary;
    final dotFillColor = widget.dotFillColor ?? colorScheme.primary;
    final dotEmptyColor =
        widget.dotEmptyColor ?? colorScheme.surfaceContainerHighest;
    final correctColor = widget.correctColor ?? colorScheme.primary;
    final wrongColor = widget.wrongColor ?? colorScheme.error;

    return GestureDetector(
      onPanStart: _handlePanStart,
      onPanUpdate: _handlePanUpdate,
      onPanEnd: _handlePanEnd,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(
          painter: _PatternPainter(
            path: _path,
            cellSize: widget.size / _dotsPerRow,
            dotRadiusFraction: _dotRadiusFraction,
            lineWidthFraction: _lineWidthFraction,
            lineColor: lineColor,
            dotFillColor: dotFillColor,
            dotEmptyColor: dotEmptyColor,
            correctColor: correctColor,
            wrongColor: wrongColor,
            showError: widget.showError,
          ),
        ),
      ),
    );
  }
}

class _PatternPainter extends CustomPainter {
  _PatternPainter({
    required this.path,
    required this.cellSize,
    required this.dotRadiusFraction,
    required this.lineWidthFraction,
    required this.lineColor,
    required this.dotFillColor,
    required this.dotEmptyColor,
    required this.correctColor,
    required this.wrongColor,
    required this.showError,
  });

  final List<int> path;
  final double cellSize;
  final double dotRadiusFraction;
  final double lineWidthFraction;
  final Color lineColor;
  final Color dotFillColor;
  final Color dotEmptyColor;
  final Color correctColor;
  final Color wrongColor;
  final bool showError;

  Offset _center(int index) {
    final row = index ~/ 3;
    final col = index % 3;
    return Offset(cellSize * (0.5 + col), cellSize * (0.5 + row));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final dotRadius = cellSize * dotRadiusFraction;
    final linePaint = Paint()
      ..color = showError ? wrongColor : lineColor
      ..strokeWidth = cellSize * lineWidthFraction
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    if (path.length >= 2) {
      for (var i = 0; i < path.length - 1; i++) {
        final from = _center(path[i]);
        final to = _center(path[i + 1]);
        canvas.drawLine(from, to, linePaint);
      }
    }

    for (var i = 0; i < 9; i++) {
      final center = _center(i);
      final isVisited = path.contains(i);

      final fillPaint = Paint()
        ..style = PaintingStyle.fill
        ..color = isVisited
            ? (showError ? wrongColor.withAlpha(180) : dotFillColor)
            : dotEmptyColor.withAlpha(80);

      final borderPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = isVisited
            ? (showError ? wrongColor : dotFillColor)
            : (path.isNotEmpty ? dotEmptyColor : dotEmptyColor.withAlpha(60));

      canvas.drawCircle(center, dotRadius, fillPaint);
      canvas.drawCircle(center, dotRadius, borderPaint);

      if (isVisited) {
        canvas.drawCircle(
          center,
          dotRadius * 0.35,
          Paint()..color = showError ? wrongColor : correctColor,
        );
      }
    }

    if (path.isNotEmpty) {
      final last = _center(path.last);
      final glowPaint = Paint()
        ..color = lineColor.withAlpha(60)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(last, dotRadius * 1.8, glowPaint);
    }
  }

  @override
  bool shouldRepaint(_PatternPainter oldDelegate) =>
      oldDelegate.path != path ||
      oldDelegate.showError != showError ||
      oldDelegate.lineColor != lineColor;
}
