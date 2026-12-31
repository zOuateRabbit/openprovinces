import 'dart:math' as math;

/// A position on the map, in km from the map's top-left corner.
class Point {
  final double x;
  final double y;

  const Point(this.x, this.y);

  /// Straight-line distance to [other], in km.
  double distanceTo(Point other) {
    final dx = other.x - x;
    final dy = other.y - y;
    return math.sqrt(dx * dx + dy * dy);
  }

  /// From JSON `[x, y]`.
  factory Point.fromJson(List<dynamic> json) =>
      Point((json[0] as num).toDouble(), (json[1] as num).toDouble());
}

/// The kind of land a province is made of. Defenders get a bonus on some.
enum Terrain { plains, hills, mountains, forest, urban }

/// A province as drawn on the map: everything that never changes during a match.
class MapProvince {
  final String id;
  final String name;
  final Point city; // where troops appear and armies stand
  final Terrain terrain;
  final double baseRecruitment; // recruits per day, before multipliers
  final double height; // of its city, in metres above the sea
  final bool isCapital;

  const MapProvince({
    required this.id,
    required this.name,
    required this.city,
    required this.terrain,
    required this.baseRecruitment,
    this.height = 0,
    this.isCapital = false,
  });

  factory MapProvince.fromJson(Map<String, dynamic> json) => MapProvince(
    id: json['id'] as String,
    name: json['name'] as String,
    city: Point.fromJson(json['city'] as List<dynamic>),
    terrain: Terrain.values.byName(json['terrain'] as String),
    baseRecruitment: (json['baseRecruitment'] as num).toDouble(),
    height: (json['height'] as num?)?.toDouble() ?? 0,
    isCapital: json['isCapital'] as bool? ?? false,
  );
}

/// A piece of a road that climbs or falls evenly, from [fromKm] to [toKm]
/// (from the road's provinceA end). [slope]: how much it climbs in that
/// direction, in percent (metres per 100 m); below 0, it falls.
typedef Slope = ({double fromKm, double toKm, double slope});

/// A road between two provinces' cities.
class Road {
  final String id;
  final String provinceA;
  final String provinceB;
  final List<Point> points; // from A's city to B's city; 2 points = straight
  final double quality; // speed factor, 1.0 = normal road

  /// The height of each of its [points], in metres above the sea; between
  /// two points it climbs or falls evenly.
  final List<double> heights;

  // Not `const`: the lists are copied into unmodifiable ones.
  /// [heights]: one per point, null where it isn't known (then it climbs
  /// evenly between the known ones around it); without any, it is flat.
  Road({
    required this.id,
    required this.provinceA,
    required this.provinceB,
    required List<Point> points,
    this.quality = 1.0,
    List<double?> heights = const [],
  }) : points = List.unmodifiable(points),
       heights = List.unmodifiable(_filledIn(points, heights));

  /// [heights] with the unknown ones filled in, along [points].
  static List<double> _filledIn(List<Point> points, List<double?> heights) {
    if (heights.isEmpty) return List.filled(points.length, 0);
    if (heights.length != points.length) {
      throw ArgumentError('${points.length} points, ${heights.length} heights');
    }
    final km = [0.0];
    for (var i = 1; i < points.length; i++) {
      km.add(km.last + points[i - 1].distanceTo(points[i]));
    }
    double at(int i) {
      if (heights[i] case final known?) return known;
      var before = i, after = i;
      while (before >= 0 && heights[before] == null) {
        before--;
      }
      while (after < heights.length && heights[after] == null) {
        after++;
      }
      if (before < 0 && after == heights.length) return 0;
      if (before < 0) return heights[after]!;
      if (after == heights.length) return heights[before]!;
      final length = km[after] - km[before];
      if (length == 0) return heights[before]!;
      return heights[before]! +
          (heights[after]! - heights[before]!) * (km[i] - km[before]) / length;
    }

    return [for (var i = 0; i < points.length; i++) at(i)];
  }

  /// Its pieces between two points, from its provinceA end, with their
  /// slope; computed once on first use.
  late final List<Slope> slopes = () {
    final pieces = <Slope>[];
    var from = 0.0;
    for (var i = 1; i < points.length; i++) {
      final km = points[i - 1].distanceTo(points[i]);
      if (km == 0) continue;
      pieces.add((
        fromKm: from,
        toKm: from + km,
        slope: (heights[i] - heights[i - 1]) / (km * 1000) * 100,
      ));
      from += km;
    }
    return List<Slope>.unmodifiable(pieces);
  }();

  /// Length in km along all its points, computed once on first use.
  late final double length = _computeLength();

  double _computeLength() {
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += points[i - 1].distanceTo(points[i]);
    }
    return total;
  }

  /// Whether this road starts or ends at [provinceId].
  bool touches(String provinceId) =>
      provinceId == provinceA || provinceId == provinceB;

  /// The province at the other end of this road, seen from [provinceId].
  String otherEnd(String provinceId) {
    if (provinceId == provinceA) return provinceB;
    if (provinceId == provinceB) return provinceA;
    throw ArgumentError('Road $id does not touch $provinceId');
  }

  /// From JSON; the file says `from`/`to` where the class says
  /// `provinceA`/`provinceB`. A point may have its height as a third
  /// number; the road's ends are as high as their cities ([cityHeights], by
  /// province id).
  factory Road.fromJson(
    Map<String, dynamic> json, {
    Map<String, double> cityHeights = const {},
  }) {
    final from = json['from'] as String;
    final to = json['to'] as String;
    final points = (json['points'] as List<dynamic>).cast<List<dynamic>>();
    final last = points.length - 1;
    return Road(
      id: json['id'] as String,
      provinceA: from,
      provinceB: to,
      points: [for (final p in points) Point.fromJson(p)],
      quality: (json['quality'] as num?)?.toDouble() ?? 1.0,
      heights: [
        for (final (i, p) in points.indexed)
          i == 0
              ? cityHeights[from] ?? 0
              : i == last
              ? cityHeights[to] ?? 0
              : p.length > 2
              ? (p[2] as num).toDouble()
              : null,
      ],
    );
  }
}

/// A whole map: its provinces and the roads between them.
class GameMap {
  final String id;
  final String name;
  final List<MapProvince> provinces;
  final List<Road> roads;

  // Not `const`: the lists are copied into unmodifiable ones.
  GameMap({
    required this.id,
    required this.name,
    required List<MapProvince> provinces,
    required List<Road> roads,
  }) : provinces = List.unmodifiable(provinces),
       roads = List.unmodifiable(roads);

  /// Whether anything on it is higher or lower than the rest; false for a
  /// map without heights.
  late final bool hasHeights =
      provinces.any((p) => p.height != 0) ||
      roads.any((r) => r.heights.any((h) => h != 0));

  /// Roads by id, built once on first use.
  late final Map<String, Road> _roadsById = {for (final r in roads) r.id: r};

  /// The road with this [id].
  Road road(String id) =>
      _roadsById[id] ?? (throw ArgumentError('No road $id on map ${this.id}'));

  /// Provinces by id, built once on first use.
  late final Map<String, MapProvince> _provincesById = {
    for (final p in provinces) p.id: p,
  };

  /// The province with this [id].
  MapProvince province(String id) =>
      _provincesById[id] ??
      (throw ArgumentError('No province $id on map ${this.id}'));

  /// Roads by province, built once on first use.
  late final Map<String, List<Road>> _roadsByProvince = () {
    final index = {for (final p in provinces) p.id: <Road>[]};
    for (final r in roads) {
      index[r.provinceA]!.add(r);
      index[r.provinceB]!.add(r);
    }
    return index;
  }();

  /// Whether the map has a province with this [id].
  bool hasProvince(String id) => _roadsByProvince.containsKey(id);

  /// The roads that start or end at [provinceId].
  List<Road> roadsOf(String provinceId) =>
      _roadsByProvince[provinceId] ??
      (throw ArgumentError('No province $provinceId on map $id'));

  factory GameMap.fromJson(Map<String, dynamic> json) {
    final provinces = [
      for (final p in json['provinces'] as List<dynamic>)
        MapProvince.fromJson(p as Map<String, dynamic>),
    ];
    final cityHeights = {for (final p in provinces) p.id: p.height};
    return GameMap(
      id: json['id'] as String,
      name: json['name'] as String,
      provinces: provinces,
      roads: [
        for (final r in json['roads'] as List<dynamic>)
          Road.fromJson(r as Map<String, dynamic>, cityHeights: cityHeights),
      ],
    );
  }
}
