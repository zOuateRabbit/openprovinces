import '../model/game_map.dart';
import '../model/match_state.dart';

/// Where [army] is on the map, in km: its city, or a point along its road.
Point positionOf(Army army, GameMap map) {
  final roadId = army.roadId;
  if (roadId == null) return map.province(army.provinceId).city;

  final road = map.road(roadId);
  // The road's points, starting from the city the army left.
  final points = road.provinceA == army.provinceId
      ? road.points
      : road.points.reversed.toList();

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
