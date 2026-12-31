import 'dart:math';

import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import 'contours.dart';
import 'map_layout.dart';

/// The height of the land all over a map, in metres, worked out from what
/// the map says: the heights of its cities and along its roads. Smooth, and
/// right on the roads; away from them it turns into made-up hills. Only a
/// picture: no rule uses it. (Until maps come with their whole land.)
class Land {
  factory Land(GameMap map) => _lands[map] ??= Land._(map);

  Land._(GameMap map) {
    // Known heights: every so often along the roads, and in the cities.
    final roadsKm = map.roads.fold(0.0, (km, r) => km + r.length);
    final every = max(1.5, roadsKm / 150);
    void know(Point at, double height) {
      if (_known.any((k) => k.at.distanceTo(at) < every / 2)) return;
      _known.add((at: at, height: height));
    }

    for (final p in map.provinces) {
      know(p.city, p.height);
    }
    for (final r in map.roads) {
      final parts = max(1, (r.length / every).round());
      for (var i = 1; i < parts; i++) {
        final km = r.length * i / parts;
        know(pointOnRoad(r, r.provinceA, km), heightAt(r, km));
      }
    }
    final heights = [for (final k in _known) k.height];
    _middle = (heights.reduce(max) + heights.reduce(min)) / 2;
    _swing = (heights.reduce(max) - heights.reduce(min)) / 5;
    _weights = _solve();
  }

  static final _lands = Expando<Land>();

  final _known = <({Point at, double height})>[];
  late final double _middle; // of the known heights
  late final double _swing; // of the made-up hills
  late final List<double> _weights; // one per known height, then the plane

  /// Up to this far from a known height the land follows them; from
  /// [_wildKm], it is all made up.
  static const _knownKm = 2.5;
  static const _wildKm = 10.0;

  /// A thin plate bent through the known heights: how much a point pulls
  /// on another, by the square of their distance.
  static double _pull(double squared) =>
      squared == 0 ? 0 : squared * log(squared);

  /// The height at ([x], [y]) km.
  double at(double x, double y) {
    final n = _known.length;
    var height = _weights[n] + _weights[n + 1] * x + _weights[n + 2] * y;
    var nearest = double.infinity;
    for (var i = 0; i < n; i++) {
      final dx = x - _known[i].at.x;
      final dy = y - _known[i].at.y;
      final squared = dx * dx + dy * dy;
      height += _weights[i] * _pull(squared);
      if (squared < nearest) nearest = squared;
    }
    final far = ((sqrt(nearest) - _knownKm) / (_wildKm - _knownKm)).clamp(
      0.0,
      1.0,
    );
    if (far == 0) return height;
    final wild = far * far * (3 - 2 * far); // eased in and out
    final hills = _middle + _swing * wavyLand(x * 15, y * 15);
    return height * (1 - wild) + hills * wild;
  }

  /// The weights that make the plate go through every known height.
  List<double> _solve() {
    final n = _known.length;
    final size = n + 3;
    // One row per known height, then three that keep the plate from
    // bending without end; the last column is what each must give.
    final m = [for (var i = 0; i < size; i++) List.filled(size + 1, 0.0)];
    for (final (i, k) in _known.indexed) {
      for (final (j, o) in _known.indexed) {
        final dx = k.at.x - o.at.x;
        final dy = k.at.y - o.at.y;
        m[i][j] = _pull(dx * dx + dy * dy);
      }
      for (final (c, value) in [1.0, k.at.x, k.at.y].indexed) {
        m[i][n + c] = value;
        m[n + c][i] = value;
      }
      m[i][size] = k.height;
    }
    // Gauss's elimination, on the largest number left in each column.
    for (var c = 0; c < size; c++) {
      var best = c;
      for (var r = c + 1; r < size; r++) {
        if (m[r][c].abs() > m[best][c].abs()) best = r;
      }
      final row = m[best];
      m[best] = m[c];
      m[c] = row;
      if (m[c][c].abs() < 1e-9) continue; // all in a line: that way is flat
      for (var r = 0; r < size; r++) {
        if (r == c || m[r][c] == 0) continue;
        final times = m[r][c] / m[c][c];
        for (var j = c; j <= size; j++) {
          m[r][j] -= times * m[c][j];
        }
      }
    }
    return [
      for (var i = 0; i < size; i++)
        m[i][i].abs() < 1e-9 ? 0 : m[i][size] / m[i][i],
    ];
  }

  Rect? _area;
  late Contours _contours;

  /// The contour lines over at least [area] (in km): one every 25 m, a
  /// main one every 100 m. Kept until a larger area is asked for.
  Contours contours(Rect area) {
    final kept = _area;
    if (kept != null &&
        kept.contains(area.topLeft) &&
        kept.contains(area.bottomRight)) {
      return _contours;
    }
    // With some room, so that resizing a window rarely starts it again.
    final wider = area.inflate(max(area.width, area.height) * 0.1);
    _area = wider;
    return _contours = contoursOf(
      wider,
      at,
      step: max(wider.width, wider.height) / 200,
      between: 25,
    );
  }
}

/// The ground under the game's map, as on the welcome page: its contour
/// lines (if it has heights) and a grid of 10 km.
class LandPainter extends CustomPainter {
  LandPainter(this.map, this.transform, this.scheme)
    : super(repaint: transform);

  final GameMap map;
  final TransformationController transform; // zoom and pan
  final ColorScheme scheme;

  static const gridKm = 10.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final layout = MapLayout.fromMatrix(map, size, transform.value);
    final area = layout.wholeKm;
    if (area.isEmpty) return;
    final scale = layout.scale * layout.zoom;
    final origin = layout.toScreen(const Point(0, 0));
    canvas
      ..clipRect(Offset.zero & size)
      ..drawColor(scheme.surfaceContainerLow, BlendMode.src)
      ..translate(origin.dx, origin.dy)
      ..scale(scale);
    if (map.hasHeights) {
      paintContours(canvas, Land(map).contours(area), scheme, scale: scale);
    }
    final grid = gridLine(scheme, scale: scale);
    double first(double from) => (from / gridKm).ceil() * gridKm;
    for (var x = first(area.left); x < area.right; x += gridKm) {
      canvas.drawLine(Offset(x, area.top), Offset(x, area.bottom), grid);
    }
    for (var y = first(area.top); y < area.bottom; y += gridKm) {
      canvas.drawLine(Offset(area.left, y), Offset(area.right, y), grid);
    }
  }

  @override
  bool shouldRepaint(LandPainter old) =>
      old.map != map || old.transform != transform || old.scheme != scheme;
}
