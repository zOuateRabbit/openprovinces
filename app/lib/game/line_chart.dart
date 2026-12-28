import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// One line of a [LineChart]: its name and colour, and a value at each of
/// the chart's times (null: none then, e.g. not in the battle yet).
typedef ChartSeries = ({String name, Color color, List<double?> values});

/// Lines over time, drawn by our own painter: time across (at [times]),
/// values up from 0. Hovering shows the nearest time: [timeLabel] of it,
/// then a line per series ([tipLine], by default "name: value").
class LineChart extends StatefulWidget {
  const LineChart({
    super.key,
    required this.times,
    required this.series,
    required this.valueLabel,
    required this.timeLabel,
    this.tipLine,
  });

  final List<DateTime> times;
  final List<ChartSeries> series;

  /// A value as text, for the axis and the tip: e.g. "10k".
  final String Function(double value) valueLabel;

  /// A time as text, for the axis and the tip: e.g. "+5h" or "2 June".
  final String Function(DateTime time) timeLabel;

  /// The tip's line for series [s] at time [i]; null: "name: value".
  final String Function(int s, int i)? tipLine;

  @override
  State<LineChart> createState() => _LineChartState();
}

class _LineChartState extends State<LineChart> {
  int? _hovered; // the time under the pointer

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        final chart = _ChartPainter(
          times: widget.times,
          series: widget.series,
          valueLabel: widget.valueLabel,
          timeLabel: widget.timeLabel,
          hovered: _hovered,
          ink: theme.colorScheme.onSurface,
          labelStyle: theme.textTheme.bodySmall!,
        );
        final hovered = _hovered;
        return MouseRegion(
          onHover: (e) => setState(
            () => _hovered = chart.nearest(size, e.localPosition.dx),
          ),
          onExit: (_) => setState(() => _hovered = null),
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: chart)),
              if (hovered != null)
                Positioned(
                  // Beside the hovered time, on the side with more room.
                  left: chart.xOf(size, hovered) < size.width / 2
                      ? chart.xOf(size, hovered) + 8
                      : null,
                  right: chart.xOf(size, hovered) >= size.width / 2
                      ? size.width - chart.xOf(size, hovered) + 8
                      : null,
                  top: 0,
                  child: _tip(theme, hovered),
                ),
            ],
          ),
        );
      },
    );
  }

  /// The hovered time, then a line per series in its colour.
  Widget _tip(ThemeData theme, int i) => Card(
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.timeLabel(widget.times[i]),
            style: theme.textTheme.labelMedium,
          ),
          for (final (s, series) in widget.series.indexed)
            if (series.values[i] case final v?)
              Text(
                widget.tipLine?.call(s, i) ??
                    '${series.name}: ${widget.valueLabel(v)}',
                style: TextStyle(color: series.color),
              ),
        ],
      ),
    ),
  );
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.times,
    required this.series,
    required this.valueLabel,
    required this.timeLabel,
    required this.hovered,
    required this.ink,
    required this.labelStyle,
  });

  final List<DateTime> times;
  final List<ChartSeries> series;
  final String Function(double) valueLabel;
  final String Function(DateTime) timeLabel;
  final int? hovered;
  final Color ink;
  final TextStyle labelStyle;

  /// Room for the labels: values at the left, times at the bottom.
  static const _left = 44.0;
  static const _bottom = 20.0;

  DateTime get _start => times.first;

  /// The time the chart spans, in microseconds: at least an hour.
  int get _span => math.max(
    times.last.difference(_start).inMicroseconds,
    const Duration(hours: 1).inMicroseconds,
  );

  double get _max => math.max(
    1,
    series.fold(
      0.0,
      (m, s) => s.values.fold(m, (m, v) => v == null ? m : math.max(m, v)),
    ),
  );

  double xOf(Size size, int i) =>
      _left +
      (size.width - _left) * times[i].difference(_start).inMicroseconds / _span;

  double _yOf(Size size, double v) => (size.height - _bottom) * (1 - v / _max);

  /// The time nearest [x].
  int nearest(Size size, double x) {
    var best = 0;
    for (var i = 1; i < times.length; i++) {
      if ((xOf(size, i) - x).abs() < (xOf(size, best) - x).abs()) best = i;
    }
    return best;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final axis = Paint()
      ..color = ink.withValues(alpha: 0.3)
      ..strokeWidth = 1;
    final bottom = size.height - _bottom;
    canvas.drawLine(Offset(_left, 0), Offset(_left, bottom), axis);
    canvas.drawLine(Offset(_left, bottom), Offset(size.width, bottom), axis);

    // Labels: the top value and 0 at the left, the first and last times.
    _label(canvas, valueLabel(_max), Offset.zero);
    _label(canvas, valueLabel(0), Offset(0, bottom - 14));
    _label(canvas, timeLabel(times.first), Offset(_left, bottom + 4));
    if (times.length > 1) {
      _label(
        canvas,
        timeLabel(times.last),
        Offset(size.width, bottom + 4),
        alignRight: true,
      );
    }

    for (final s in series) {
      final line = Path();
      var started = false;
      for (final (i, v) in s.values.indexed) {
        if (v == null) continue;
        final point = Offset(xOf(size, i), _yOf(size, v));
        started
            ? line.lineTo(point.dx, point.dy)
            : line.moveTo(point.dx, point.dy);
        started = true;
      }
      canvas.drawPath(
        line,
        Paint()
          ..color = s.color
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke,
      );
      // A lone value (one time only): a dot, or nothing would show.
      if (s.values.where((v) => v != null).length == 1) {
        final i = s.values.indexWhere((v) => v != null);
        canvas.drawCircle(
          Offset(xOf(size, i), _yOf(size, s.values[i]!)),
          3,
          Paint()..color = s.color,
        );
      }
    }

    // The hovered time: a thin line across.
    final h = hovered;
    if (h != null) {
      final x = xOf(size, h);
      canvas.drawLine(Offset(x, 0), Offset(x, bottom), axis);
    }
  }

  void _label(
    Canvas canvas,
    String text,
    Offset at, {
    bool alignRight = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, alignRight ? at - Offset(painter.width, 0) : at);
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.times != times ||
      old.series != series ||
      old.hovered != hovered ||
      old.ink != ink;
}
