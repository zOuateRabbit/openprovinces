import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:material_ui/material_ui.dart';

/// Contour lines: segments (x1, y1, x2, y2...), the main ones (thicker)
/// apart.
typedef Contours = ({Float32List main, Float32List others});

/// The contour lines of the land in [area], [height] high at each (x, y):
/// one every [between], every fourth a main one. Found on a grid of
/// [step]: in each square, where a height crosses its sides.
Contours contoursOf(
  Rect area,
  double Function(double x, double y) height, {
  required double step,
  required double between,
}) {
  final mains = <double>[];
  final others = <double>[];
  final columns = (area.width / step).ceil();
  final rows = (area.height / step).ceil();
  // The corners' heights, in lines, a row at a time.
  List<double> rowAt(int row) => [
    for (var i = 0; i <= columns; i++)
      height(area.left + i * step, area.top + row * step) / between,
  ];
  var above = rowAt(0);
  for (var row = 0; row < rows; row++) {
    final below = rowAt(row + 1);
    final y = area.top + row * step;
    for (var i = 0; i < columns; i++) {
      final x = area.left + i * step;
      final corners = [
        (x, y),
        (x + step, y),
        (x + step, y + step),
        (x, y + step),
      ];
      final h = [above[i], above[i + 1], below[i + 1], below[i]];
      for (var level = h.reduce(min).ceil(); level <= h.reduce(max); level++) {
        final crossed = <double>[];
        for (var a = 0; a < 4; a++) {
          final b = (a + 1) % 4;
          if ((h[a] < level) == (h[b] < level)) continue;
          final t = (level - h[a]) / (h[b] - h[a]);
          crossed
            ..add(corners[a].$1 + (corners[b].$1 - corners[a].$1) * t)
            ..add(corners[a].$2 + (corners[b].$2 - corners[a].$2) * t);
        }
        (level % 4 == 0 ? mains : others).addAll(crossed);
      }
    }
    above = below;
  }
  return (
    main: Float32List.fromList(mains),
    others: Float32List.fromList(others),
  );
}

/// Draws [contours] in the theme's colour, on a canvas scaled by [scale]:
/// the lines keep their width.
void paintContours(
  Canvas canvas,
  Contours contours,
  ColorScheme scheme, {
  double scale = 1,
}) {
  Paint line(double alpha, double width) => Paint()
    ..color = scheme.primary.withValues(alpha: alpha)
    ..strokeWidth = width / scale;
  canvas
    ..drawRawPoints(PointMode.lines, contours.others, line(0.16, 1))
    ..drawRawPoints(PointMode.lines, contours.main, line(0.32, 1.4));
}

/// The thin lines of a map's grid.
Paint gridLine(ColorScheme scheme, {double scale = 1}) => Paint()
  ..color = scheme.outline.withValues(alpha: 0.18)
  ..strokeWidth = 1 / scale;

/// Made-up land at ([x], [y]), about -3 to 3 high: hills from a few waves,
/// some 200 to 1000 across.
double wavyLand(double x, double y) =>
    sin(x / 171 + y / 293 + 0.6) +
    0.9 * sin(y / 137 - x / 401 + 2.1) +
    0.6 * sin(x / 83 + y / 101 + 4.0) +
    0.45 * sin(x / 61 - y / 73 + 1.3) +
    0.2 * sin(x / 37 + y / 41);
