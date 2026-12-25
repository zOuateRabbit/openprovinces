import 'dart:math' as math;

import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

/// Draws a map as a graph: roads as lines, cities as dots.
class MapPainter extends CustomPainter {
  MapPainter(this.map);

  final GameMap map;

  // Pixels kept free around the map: room for the names under the cities.
  static const _margin = 36.0;
  static const _cityRadius = 6.0; // pixels
  static const _capitalRadius = 9.0; // pixels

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
    for (final road in map.roads) {
      // A slow road (quality < 1) is drawn lighter and thinner than a normal
      // one.
      final slow = road.quality < 1;
      final paint = Paint()
        ..color = slow ? Colors.grey.shade400 : Colors.grey.shade700
        ..strokeWidth = slow ? 1.5 : 3
        ..style = PaintingStyle.stroke;
      final start = toScreen(road.points.first);
      final path = Path()..moveTo(start.dx, start.dy);
      for (final p in road.points.skip(1)) {
        final o = toScreen(p);
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(path, paint);
    }

    // 4. Cities, with their names.
    final cityPaint = Paint()..color = Colors.indigo;
    final ringPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (final province in map.provinces) {
      final center = toScreen(province.city);
      final radius = province.isCapital ? _capitalRadius : _cityRadius;
      canvas.drawCircle(center, radius, cityPaint);
      if (province.isCapital) {
        // A white ring inside the dot marks a capital.
        canvas.drawCircle(center, radius - 3, ringPaint);
      }
      _drawName(canvas, province, center, radius);
    }
  }

  /// The province's name, centred under its city's dot.
  void _drawName(
    Canvas canvas,
    MapProvince province,
    Offset center,
    double radius,
  ) {
    final label = TextPainter(
      text: TextSpan(
        text: province.name,
        style: TextStyle(
          color: Colors.black87,
          fontSize: 12,
          fontWeight: province.isCapital ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(); // measures the text: width and height are known after this

    label.paint(canvas, center + Offset(-label.width / 2, radius + 4));
  }

  @override
  bool shouldRepaint(MapPainter oldDelegate) => oldDelegate.map != map;
}
