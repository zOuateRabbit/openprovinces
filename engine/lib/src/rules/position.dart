import '../model/game_map.dart';
import '../model/match_state.dart';

/// Where [army] is on the map, in km: its city, or a point along its road.
Point positionOf(Army army, GameMap map) {
  final roadId = army.roadId;
  if (roadId == null) return map.province(army.provinceId).city;

  final road = map.road(roadId);
  // The road's points, starting from the city the army left.
  final points = _pointsFrom(road, army.provinceId);

  // Walk the segments until the distance travelled is used up.
  var left = army.progress * road.length; // km
  for (var i = 0; i < points.length - 1; i++) {
    final a = points[i];
    final b = points[i + 1];
    final segment = a.distanceTo(b);
    if (left <= segment) {
      final t = segment == 0 ? 0.0 : left / segment; // 0..1 on this segment
      return Point(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t);
    }
    left -= segment;
  }
  return points.last; // progress 1, or a rounding hair past it
}

/// The points [army] still has to march through, in km: from where it is,
/// along the rest of its road and the roads of its path, to its
/// destination. Just its position when it is not moving.
List<Point> routeOf(Army army, GameMap map) {
  final route = [positionOf(army, map)];
  if (!army.moving) return route;

  // The bends of the current road that are still ahead of the army.
  final road = map.road(army.roadId!);
  final points = _pointsFrom(road, army.provinceId);
  final walked = army.progress * road.length; // km
  var along = 0.0;
  for (var i = 1; i < points.length; i++) {
    along += points[i - 1].distanceTo(points[i]);
    if (along > walked) route.add(points[i]);
  }

  // Then each road of the path, walked from the city it starts at.
  var at = road.otherEnd(army.provinceId);
  for (final id in army.path) {
    final next = map.road(id);
    route.addAll(_pointsFrom(next, at).skip(1)); // skip: the shared city
    at = next.otherEnd(at);
  }
  return route;
}

/// [road]'s points, starting at [provinceId]'s city.
List<Point> _pointsFrom(Road road, String provinceId) =>
    road.provinceA == provinceId ? road.points : road.points.reversed.toList();
