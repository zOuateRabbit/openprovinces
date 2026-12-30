import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:material_ui/material_ui.dart';

import '../map/player_colors.dart';
import '../map/unit_symbols.dart';

/// The welcome page's background: an old staff map, drawn by us. Contour
/// lines, and on them only what the game has: cities, roads, armies marching
/// and battles on the road. Only a picture: no game runs behind it.
class StaffMap extends StatefulWidget {
  const StaffMap({super.key, required this.moving});

  /// Whether the armies march; if not, the map stands still.
  final bool moving;

  @override
  State<StaffMap> createState() => _StaffMapState();
}

class _StaffMapState extends State<StaffMap>
    with SingleTickerProviderStateMixin {
  // One turn: every army is back where it started, so it loops unseen.
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(minutes: 2),
    value: 0.15, // the armies already on their way
  );

  @override
  void initState() {
    super.initState();
    if (widget.moving) _time.repeat();
  }

  @override
  void didUpdateWidget(StaffMap old) {
    super.didUpdateWidget(old);
    if (widget.moving == old.moving) return;
    widget.moving ? _time.repeat() : _time.stop();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: ColoredBox(
        color: scheme.surfaceContainerLow,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The land doesn't move: painted once, apart.
            RepaintBoundary(child: CustomPaint(painter: _LandPainter(scheme))),
            RepaintBoundary(
              child: CustomPaint(painter: _WarPainter(scheme, _time)),
            ),
          ],
        ),
      ),
    );
  }
}

/// The map's own size: scaled to cover the page, whatever its shape.
const _world = Size(1600, 1000);

/// Scales and centres the canvas so that [_world] covers [size].
void _cover(Canvas canvas, Size size) {
  final scale = max(size.width / _world.width, size.height / _world.height);
  canvas
    ..clipRect(Offset.zero & size)
    ..translate(
      (size.width - _world.width * scale) / 2,
      (size.height - _world.height * scale) / 2,
    )
    ..scale(scale);
}

const _west = 0; // the first player's colour
const _east = 1;

typedef _City = ({Offset at, int side, bool capital});

const List<_City> _cities = [
  (at: Offset(250, 220), side: _west, capital: false), // 0
  (at: Offset(180, 560), side: _west, capital: true),
  (at: Offset(420, 820), side: _west, capital: false),
  (at: Offset(520, 420), side: _west, capital: false),
  (at: Offset(700, 180), side: _west, capital: false),
  (at: Offset(720, 640), side: _west, capital: false), // 5
  (at: Offset(870, 400), side: _west, capital: false),
  (at: Offset(930, 860), side: _west, capital: false),
  (at: Offset(1080, 150), side: _east, capital: false),
  (at: Offset(1120, 600), side: _east, capital: false),
  (at: Offset(1280, 340), side: _east, capital: false), // 10
  (at: Offset(1300, 820), side: _east, capital: false),
  (at: Offset(1460, 560), side: _east, capital: true),
  (at: Offset(1500, 180), side: _east, capital: false),
];

/// The roads, by their two cities.
const List<(int, int)> _roads = [
  (0, 1), (0, 3), (0, 4), (1, 2), (1, 3), (2, 5), (2, 7), (3, 4), (3, 5), //
  (3, 6), (4, 6), (4, 8), (5, 6), (5, 7), (5, 9), (6, 8), (6, 9), (6, 10),
  (7, 9), (7, 11), (8, 10), (8, 13), (9, 10), (9, 11), (9, 12), (10, 12),
  (10, 13), (11, 12), (12, 13),
];

/// The road from city [a] to city [b], a little bent, each its own way.
Path _road(int a, int b) {
  // The same bend both ways: worked out from the lower city.
  final from = _cities[min(a, b)].at;
  final to = _cities[max(a, b)].at;
  final along = to - from;
  final bend = ((a * b + a + b) % 5 - 2) * 0.05;
  final mid = from + along / 2 + Offset(-along.dy, along.dx) * bend;
  final (start, end) = a < b ? (from, to) : (to, from);
  return Path()
    ..moveTo(start.dx, start.dy)
    ..quadraticBezierTo(mid.dx, mid.dy, end.dx, end.dy);
}

/// An army going there and back through [stops] (cities) once a loop,
/// [offset] of a loop ahead.
class _March {
  _March(this.stops, this.men, {this.guns = false, required this.offset});

  final List<int> stops;
  final String men;
  final bool guns;
  final double offset;

  int get side => _cities[stops.first].side;

  late final route = () {
    final path = Path();
    for (var i = 1; i < stops.length; i++) {
      final road = _road(stops[i - 1], stops[i]);
      i == 1
          ? path.addPath(road, Offset.zero)
          : path.extendWithPath(road, Offset.zero);
    }
    return path.computeMetrics().first;
  }();

  /// How far along [route] it is (0 to 1) at [time], and whether it is on
  /// its way there (or back).
  (double, bool) at(double time) {
    final turn = (time + offset) % 1;
    final there = turn < 0.5;
    final way = there ? turn * 2 : 2 - turn * 2;
    return (Curves.easeInOut.transform(way), there);
  }
}

final _marches = [
  _March(const [1, 3, 6], '18k', offset: 0.1),
  _March(const [2, 5, 7], '12k', guns: true, offset: 0.45),
  _March(const [0, 4], '6k', offset: 0.7),
  _March(const [3, 5], '9k', guns: true, offset: 0.25),
  _March(const [12, 9], '21k', offset: 0.05),
  _March(const [13, 8], '10k', guns: true, offset: 0.6),
  _March(const [11, 12], '8k', offset: 0.35),
  _March(const [12, 10], '14k', guns: true, offset: 0.8),
];

typedef _Side = ({String men, bool guns});

/// The battles: a western and an eastern army that met halfway along the
/// road between two cities. No march takes these roads.
const List<({int from, int to, _Side west, _Side east})> _battles = [
  (
    from: 6,
    to: 9,
    west: (men: '16k', guns: false),
    east: (men: '13k', guns: false),
  ),
  (
    from: 7,
    to: 11,
    west: (men: '11k', guns: true),
    east: (men: '17k', guns: false),
  ),
];

/// The land's height at ([x], [y]), about -3 to 3: hills from a few waves.
double _height(double x, double y) =>
    sin(x / 171 + y / 293 + 0.6) +
    0.9 * sin(y / 137 - x / 401 + 2.1) +
    0.6 * sin(x / 83 + y / 101 + 4.0) +
    0.45 * sin(x / 61 - y / 73 + 1.3) +
    0.2 * sin(x / 37 + y / 41);

/// The contour lines: segments (x1, y1, x2, y2...), the main ones (every
/// fourth, thicker) apart. Found on a grid: in each square, where a height
/// crosses its sides.
final ({Float32List main, Float32List others}) _contours = () {
  const step = 10.0;
  const between = 0.32; // height from one line to the next
  final mains = <double>[];
  final others = <double>[];
  for (var y = 0.0; y < _world.height; y += step) {
    for (var x = 0.0; x < _world.width; x += step) {
      final corners = [
        (x, y),
        (x + step, y),
        (x + step, y + step),
        (x, y + step),
      ];
      final h = [for (final (cx, cy) in corners) _height(cx, cy) / between];
      for (var level = h.reduce(min).ceil(); level <= h.reduce(max); level++) {
        final crossed = <double>[];
        for (var i = 0; i < 4; i++) {
          final j = (i + 1) % 4;
          if ((h[i] < level) == (h[j] < level)) continue;
          final t = (level - h[i]) / (h[j] - h[i]);
          crossed
            ..add(corners[i].$1 + (corners[j].$1 - corners[i].$1) * t)
            ..add(corners[i].$2 + (corners[j].$2 - corners[i].$2) * t);
        }
        (level % 4 == 0 ? mains : others).addAll(crossed);
      }
    }
  }
  return (
    main: Float32List.fromList(mains),
    others: Float32List.fromList(others),
  );
}();

/// The contour lines, a grid, the roads and the cities.
class _LandPainter extends CustomPainter {
  _LandPainter(this.scheme);

  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    _cover(canvas, size);
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;

    final contour = scheme.primary;
    canvas
      ..drawRawPoints(
        PointMode.lines,
        _contours.others,
        line(contour.withValues(alpha: 0.16), 1),
      )
      ..drawRawPoints(
        PointMode.lines,
        _contours.main,
        line(contour.withValues(alpha: 0.32), 1.4),
      );

    final grid = line(scheme.outline.withValues(alpha: 0.18), 1);
    for (var x = 100.0; x < _world.width; x += 200) {
      canvas.drawLine(Offset(x, 0), Offset(x, _world.height), grid);
    }
    for (var y = 100.0; y < _world.height; y += 200) {
      canvas.drawLine(Offset(0, y), Offset(_world.width, y), grid);
    }

    for (final (a, b) in _roads) {
      canvas
        ..drawPath(_road(a, b), line(scheme.surfaceContainerLow, 6))
        ..drawPath(
          _road(a, b),
          line(scheme.outline.withValues(alpha: 0.75), 2.2),
        );
    }
    for (final city in _cities) {
      final radius = city.capital ? 13.0 : 9.0;
      canvas
        ..drawCircle(
          city.at,
          radius + 3,
          Paint()..color = scheme.surfaceContainerLow,
        )
        ..drawCircle(
          city.at,
          radius,
          Paint()..color = playerColorAt(city.side),
        );
      if (city.capital) {
        canvas.drawCircle(city.at, radius + 4, line(Colors.amber, 3));
      }
    }
  }

  @override
  bool shouldRepaint(_LandPainter old) => old.scheme != scheme;
}

/// The armies: marching, or fighting on a road.
class _WarPainter extends CustomPainter {
  _WarPainter(this.scheme, this.time) : super(repaint: time);

  final ColorScheme scheme;
  final Animation<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    _cover(canvas, size);
    for (final battle in _battles) {
      final road = _road(battle.from, battle.to).computeMetrics().first;
      Offset at(double away) =>
          road.getTangentForOffset(road.length / 2 + away)!.position;
      _box(canvas, at(-68), _west, battle.west.men, guns: battle.west.guns);
      _box(canvas, at(68), _east, battle.east.men, guns: battle.east.guns);
      paintSwords(canvas, at(0), 1.9);
    }
    for (final march in _marches) {
      _march(canvas, march);
    }
  }

  /// The road ahead of it, then its box.
  void _march(Canvas canvas, _March march) {
    final color = playerColorAt(march.side);
    final (way, there) = march.at(time.value);
    final route = march.route;
    final at = route.length * way;
    canvas.drawPath(
      there ? route.extractPath(at, route.length) : route.extractPath(0, at),
      Paint()
        ..color = color.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 5,
    );
    final centre = route.getTangentForOffset(at)?.position;
    if (centre == null) return;
    _box(canvas, centre, march.side, march.men, guns: march.guns);
  }

  /// An army's box: symbol and men, as in the game.
  void _box(
    Canvas canvas,
    Offset centre,
    int side,
    String men, {
    required bool guns,
  }) {
    const scale = 1.7;
    final text = _menText(men);
    final symbol = 15 * scale;
    final box = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: centre,
        width: symbol + text.width + 14,
        height: 27,
      ),
      const Radius.circular(5),
    );
    canvas
      ..drawRRect(
        box.shift(const Offset(0, 2)),
        Paint()..color = Colors.black.withValues(alpha: 0.25),
      )
      ..drawRRect(box, Paint()..color = playerColorAt(side))
      ..drawRRect(
        box,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    paintUnitSymbol(
      canvas,
      UnitSymbolStyle.military,
      guns ? UnitKind.artillery : UnitKind.infantry,
      Offset(box.left + 7, centre.dy),
      scale,
      Colors.white,
    );
    text.paint(
      canvas,
      Offset(box.left + 7 + symbol, centre.dy - text.height / 2),
    );
  }

  @override
  bool shouldRepaint(_WarPainter old) => old.scheme != scheme;
}

final _menTexts = <String, TextPainter>{};

/// "18k", laid out once.
TextPainter _menText(String men) => _menTexts[men] ??= TextPainter(
  text: TextSpan(
    text: men,
    style: const TextStyle(
      fontFamily: 'Roboto',
      color: Colors.white,
      fontSize: 17,
      fontWeight: FontWeight.bold,
    ),
  ),
  textDirection: TextDirection.ltr,
)..layout();
