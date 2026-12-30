import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/map_layout.dart';

/// A small drawing of a game for its card: the roads, and the cities in
/// their owners' colours ([cityColors], by province).
class MiniMap extends StatelessWidget {
  const MiniMap({super.key, required this.map, required this.cityColors});

  final GameMap map;
  final Map<String, Color> cityColors;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      size: Size.infinite,
      painter: _MiniMapPainter(
        map: map,
        cityColors: cityColors,
        road: scheme.outline,
        capital: scheme.onSurface,
      ),
    );
  }
}

class _MiniMapPainter extends CustomPainter {
  _MiniMapPainter({
    required this.map,
    required this.cityColors,
    required this.road,
    required this.capital,
  });

  final GameMap map;
  final Map<String, Color> cityColors;
  final Color road;
  final Color capital;

  static const _margin = 16.0; // pixels around the map

  @override
  void paint(Canvas canvas, Size size) {
    // The big map's layout, whose margins (for the names) are too wide
    // here: laid out larger, then its middle put in ours.
    const extra = MapLayout.margin - _margin;
    final layout = MapLayout(
      map,
      Size(size.width + 2 * extra, size.height + 2 * extra),
    );
    final points = [
      for (final p in map.provinces) layout.toScreen(p.city),
      for (final r in map.roads) ...r.points.map(layout.toScreen),
    ];
    final drawn = points
        .map((p) => Rect.fromCircle(center: p, radius: 0))
        .reduce((a, b) => a.expandToInclude(b));
    final shift = size.center(Offset.zero) - drawn.center;
    canvas.translate(shift.dx, shift.dy);
    final line = Paint()
      ..color = road
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final r in map.roads) {
      canvas.drawPath(
        Path()
          ..addPolygon([for (final p in r.points) layout.toScreen(p)], false),
        line,
      );
    }
    for (final p in map.provinces) {
      final center = layout.toScreen(p.city);
      canvas.drawCircle(center, 6, Paint()..color = cityColors[p.id]!);
      if (p.isCapital) {
        canvas.drawCircle(center, 8, line..color = capital);
      }
    }
  }

  @override
  bool shouldRepaint(_MiniMapPainter old) => true; // rebuilt rarely
}
