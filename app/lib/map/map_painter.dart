import 'dart:math' as math;

import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

/// Draws a map as a graph: roads as lines, cities as dots.
class MapPainter extends CustomPainter {
  MapPainter(this.map);

  final GameMap map;

  static const _margin = 24.0; // pixels kept free around the map
  static const _cityRadius = 6.0; // pixels

  @override
  void paint(Canvas canvas, Size size) {
    // 1. The map's extent in km: the box around every point it contains.
    final points = [
      for (final p in map.provinces) p.city,
      for (final r in map.roads) ...r.points,
    ];
    final minX = points.map((p) => p.x).reduce(math.min);
    final maxX = points.map((p) => p.x).reduce(math.max);
    final minY = points.map((p) => p.y).reduce(math.min);
    final maxY = points.map((p) => p.y).reduce(math.max);

    // 2. One scale (pixels per km) for both axes, so the map isn't stretched,
    //    as big as fits inside the margins.
    final scale = math.min(
      (size.width - 2 * _margin) / math.max(maxX - minX, 1),
      (size.height - 2 * _margin) / math.max(maxY - minY, 1),
    );
    Offset toScreen(Point p) =>
        Offset(_margin + (p.x - minX) * scale, _margin + (p.y - minY) * scale);

    // 3. Roads first, so the cities are drawn on top of them.
    final roadPaint = Paint()
      ..color = Colors.grey
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (final road in map.roads) {
      final start = toScreen(road.points.first);
      final path = Path()..moveTo(start.dx, start.dy);
      for (final p in road.points.skip(1)) {
        final o = toScreen(p);
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(path, roadPaint);
    }

    // 4. Cities.
    final cityPaint = Paint()..color = Colors.indigo;
    for (final province in map.provinces) {
      canvas.drawCircle(toScreen(province.city), _cityRadius, cityPaint);
    }
  }

  @override
  bool shouldRepaint(MapPainter oldDelegate) => oldDelegate.map != map;
}
