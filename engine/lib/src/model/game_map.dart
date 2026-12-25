/// A position on the map, in km from the map's top-left corner.
class Point {
  final double x;
  final double y;

  const Point(this.x, this.y);
}

/// The kind of land a province is made of. Defenders get a bonus on some.
enum Terrain { plains, hills, mountains, forest, urban }

/// A province as drawn on the map: everything that never changes during a match.
class MapProvince {
  final String id;
  final String name;
  final Point city; // where troops appear and armies stand
  final Terrain terrain;
  final double baseProduction; // troops per day, before multipliers
  final bool isCapital;

  const MapProvince({
    required this.id,
    required this.name,
    required this.city,
    required this.terrain,
    required this.baseProduction,
    this.isCapital = false,
  });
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
}
