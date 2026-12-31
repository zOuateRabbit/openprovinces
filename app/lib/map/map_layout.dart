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
    return MapLayout._(map, size, minX, minY, scale, zoom, pan);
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
    this.size,
    this._minX,
    this._minY,
    this.scale,
    this.zoom,
    this.pan,
  );

  final GameMap map;

  /// The widget the map is drawn on: what shows of it.
  final Size size;

  /// Whether [box] is wholly on the widget, not cut by its edges.
  bool shows(Rect box) =>
      (Offset.zero & size).contains(box.topLeft) &&
      (Offset.zero & size).contains(box.bottomRight - const Offset(0.01, 0.01));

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

  /// The spot on the map under [pos], in km.
  Point toKm(Offset pos) {
    final base = (pos - pan) / zoom;
    return Point(
      _minX + (base.dx - margin) / scale,
      _minY + (base.dy - margin) / scale,
    );
  }

  /// All that shows at zoom 1, in km: the map and the ground around it.
  /// (Never more: the view can't zoom out or pan past it.)
  Rect get wholeKm => Rect.fromLTWH(
    _minX - margin / scale,
    _minY - margin / scale,
    size.width / scale,
    size.height / scale,
  );

  /// The province whose city circle contains [pos], or null.
  MapProvince? provinceAt(Offset pos) {
    for (final p in map.provinces) {
      if ((toScreen(p.city) - pos).distance <= radiusOf(p)) return p;
    }
    return null;
  }

  /// The road closest to [pos] if within [roadTolerance], or null.
  Road? roadAt(Offset pos) => roadSpotAt(pos)?.road;

  /// The spot of the road closest to [pos] (the point of the road nearest
  /// to it, in km from the road's provinceA end) if within [roadTolerance],
  /// or null.
  RoadSpot? roadSpotAt(Offset pos) {
    RoadSpot? best;
    var bestDistance = roadTolerance;
    for (final road in map.roads) {
      final screen = road.points.map(toScreen).toList();
      var before = 0.0; // km along the road where this segment starts
      for (var i = 0; i < screen.length - 1; i++) {
        final (:distance, :t) = _closestOnSegment(
          pos,
          screen[i],
          screen[i + 1],
        );
        final km = road.points[i].distanceTo(road.points[i + 1]);
        if (distance <= bestDistance) {
          best = (road: road, km: before + t * km);
          bestDistance = distance;
        }
        before += km;
      }
    }
    return best;
  }

  /// How far [p] is from the segment from [a] to [b], and where the closest
  /// point is along it ([t]: 0 at a, 1 at b).
  static ({double distance, double t}) _closestOnSegment(
    Offset p,
    Offset a,
    Offset b,
  ) {
    final ab = b - a;
    final lengthSquared = ab.dx * ab.dx + ab.dy * ab.dy;
    if (lengthSquared == 0) return (distance: (p - a).distance, t: 0);
    final ap = p - a;
    final t = ((ap.dx * ab.dx + ap.dy * ab.dy) / lengthSquared).clamp(0.0, 1.0);
    return (distance: (p - (a + ab * t)).distance, t: t);
  }
}

/// A spot on a road: [km] along it from its provinceA end.
typedef RoadSpot = ({Road road, double km});
