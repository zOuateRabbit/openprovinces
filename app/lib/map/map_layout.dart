import 'dart:math' as math;

import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

/// Where a map is drawn on a widget of a given size, at a given zoom and
/// pan: converts km to pixels and finds which city or road is under a pixel.
class MapLayout {
  /// Fits [map] inside [size], keeping [margin] pixels free around it,
  /// then zooms by [zoom] and shifts by [pan] pixels.
  factory MapLayout(
    GameMap map,
    Size size, {
    double zoom = 1,
    Offset pan = Offset.zero,
  }) {
    // The map's extent in km: the box around every point it contains.
    final points = [
      for (final p in map.provinces) p.city,
      for (final r in map.roads) ...r.points,
    ];
    final minX = points.map((p) => p.x).reduce(math.min);
    final maxX = points.map((p) => p.x).reduce(math.max);
    final minY = points.map((p) => p.y).reduce(math.min);
    final maxY = points.map((p) => p.y).reduce(math.max);

    // One scale (pixels per km) for both axes, so the map isn't stretched,
    // as big as fits inside the margins.
    final scale = math.min(
      (size.width - 2 * margin) / math.max(maxX - minX, 1),
      (size.height - 2 * margin) / math.max(maxY - minY, 1),
    );
    return MapLayout._(map, minX, minY, scale, zoom, pan);
  }

  /// The layout for the zoom and pan held in an InteractiveViewer's matrix.
  factory MapLayout.fromMatrix(GameMap map, Size size, Matrix4 m) {
    final t = m.getTranslation();
    return MapLayout(
      map,
      size,
      zoom: m.getMaxScaleOnAxis(),
      pan: Offset(t.x, t.y),
    );
  }

  MapLayout._(
    this.map,
    this._minX,
    this._minY,
    this.scale,
    this.zoom,
    this.pan,
  );

  final GameMap map;
  final double _minX;
  final double _minY;

  /// Pixels per km at zoom 1 (the whole map fits).
  final double scale;

  /// 1 = the whole map fits, up to 8.
  final double zoom;

  /// Pixels the zoomed map is shifted by.
  final Offset pan;

  /// How much symbols grow: by √zoom, so they grow slower than the map.
  double get symbolScale => math.sqrt(zoom);

  /// Pixels kept free around the map: room for the names under the cities.
  static const margin = 36.0;
  static const cityRadius = 11.0; // pixels: room for a letter
  static const capitalRadius = 14.0; // pixels

  /// How far (pixels) from a road the pointer can be and still "touch" it.
  static const roadTolerance = 6.0;

  /// A city's circle radius in pixels: it depends on the zoom.
  double radiusOf(MapProvince p) =>
      (p.isCapital ? capitalRadius : cityRadius) * symbolScale;

  /// Base position (zoom 1), zoomed and shifted: the same maths
  /// InteractiveViewer uses, so its gestures and our drawing agree.
  Offset toScreen(Point p) =>
      Offset(margin + (p.x - _minX) * scale, margin + (p.y - _minY) * scale) *
          zoom +
      pan;

  /// The province whose city circle contains [pos], or null.
  MapProvince? provinceAt(Offset pos) {
    for (final p in map.provinces) {
      if ((toScreen(p.city) - pos).distance <= radiusOf(p)) return p;
    }
    return null;
  }

  /// How close (pixels at zoom 1) to a counter's centre counts as on it.
  static const armyHitRadius = 10.0;

  /// Space between two stacked army counters, before symbolScale.
  static const armyStackStep = 16.0;

  /// Where [army]'s counter is drawn: on its point on the road, or at the
  /// top right of its city's circle; several armies in one city (all of
  /// [armies] standing there) are stacked upwards, in list order. The
  /// painter and armyAt both use this.
  Offset armyCenter(Army army, List<Army> armies) {
    final at = toScreen(positionOf(army, map));
    if (army.roadId != null) return at;
    final inCity = [
      for (final a in armies)
        if (a.roadId == null && a.provinceId == army.provinceId) a.id,
    ];
    final corner =
        at + const Offset(1, -1) * radiusOf(map.province(army.provinceId));
    final level = inCity.indexOf(army.id);
    return corner - Offset(0, level * armyStackStep * symbolScale);
  }

  /// The army whose counter is under [pos], or null. Later armies are drawn
  /// on top, so they are tested first.
  Army? armyAt(Offset pos, List<Army> armies) {
    for (final army in armies.reversed) {
      final center = armyCenter(army, armies);
      if ((center - pos).distance <= armyHitRadius * symbolScale) {
        return army;
      }
    }
    return null;
  }

  /// The road closest to [pos] if within [roadTolerance], or null.
  Road? roadAt(Offset pos) {
    Road? best;
    var bestDistance = roadTolerance;
    for (final road in map.roads) {
      final screen = road.points.map(toScreen).toList();
      for (var i = 0; i < screen.length - 1; i++) {
        final d = _distanceToSegment(pos, screen[i], screen[i + 1]);
        if (d <= bestDistance) {
          best = road;
          bestDistance = d;
        }
      }
    }
    return best;
  }

  /// Distance from [p] to the segment from [a] to [b].
  static double _distanceToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final lengthSquared = ab.dx * ab.dx + ab.dy * ab.dy;
    if (lengthSquared == 0) return (p - a).distance;
    // t: where the closest point is along the segment, 0 at a, 1 at b.
    final ap = p - a;
    final t = ((ap.dx * ab.dx + ap.dy * ab.dy) / lengthSquared).clamp(0.0, 1.0);
    return (p - (a + ab * t)).distance;
  }
}
