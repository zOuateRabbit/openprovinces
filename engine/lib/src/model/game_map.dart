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
  final bool isCapital;

  const MapProvince({
    required this.id,
    required this.name,
    required this.city,
    required this.terrain,
    required this.baseRecruitment,
    this.isCapital = false,
  });

  factory MapProvince.fromJson(Map<String, dynamic> json) => MapProvince(
    id: json['id'] as String,
    name: json['name'] as String,
    city: Point.fromJson(json['city'] as List<dynamic>),
    terrain: Terrain.values.byName(json['terrain'] as String),
    baseRecruitment: (json['baseRecruitment'] as num).toDouble(),
    isCapital: json['isCapital'] as bool? ?? false,
  );
}

/// A road between two provinces' cities.
class Road {
  final String id;
  final String provinceA;
  final String provinceB;
  final List<Point> points; // from A's city to B's city; 2 points = straight
  final double quality; // speed factor, 1.0 = normal road

  // Not `const`: the list is copied into an unmodifiable one.
  Road({
    required this.id,
    required this.provinceA,
    required this.provinceB,
    required List<Point> points,
    this.quality = 1.0,
  }) : points = List.unmodifiable(points);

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
  /// `provinceA`/`provinceB`.
  factory Road.fromJson(Map<String, dynamic> json) => Road(
    id: json['id'] as String,
    provinceA: json['from'] as String,
    provinceB: json['to'] as String,
    points: [
      for (final p in json['points'] as List<dynamic>)
        Point.fromJson(p as List<dynamic>),
    ],
    quality: (json['quality'] as num?)?.toDouble() ?? 1.0,
  );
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

  factory GameMap.fromJson(Map<String, dynamic> json) => GameMap(
    id: json['id'] as String,
    name: json['name'] as String,
    provinces: [
      for (final p in json['provinces'] as List<dynamic>)
        MapProvince.fromJson(p as Map<String, dynamic>),
    ],
    roads: [
      for (final r in json['roads'] as List<dynamic>)
        Road.fromJson(r as Map<String, dynamic>),
    ],
  );
}
