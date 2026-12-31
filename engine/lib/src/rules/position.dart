import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'heights.dart';
import 'movement.dart';
import 'orders.dart';
import 'trains.dart';

/// Where [army] is on the map, in km: its city, or a point along its road.
Point positionOf(Army army, GameMap map) {
  final roadId = army.roadId;
  if (roadId == null) return map.province(army.provinceId).city;

  final road = map.road(roadId);
  return pointOnRoad(road, army.provinceId, army.progress * road.length);
}

/// How high [army] stands, in metres: at its city's height, or its spot's
/// along its road.
double heightOf(Army army, GameMap map) {
  final roadId = army.roadId;
  if (roadId == null) return map.province(army.provinceId).height;
  final road = map.road(roadId);
  return heightAt(road, kmFromA(road, army.provinceId, army.progress));
}

/// Where a battle is: its city, or its spot on its road.
Point battleSpot(Battle battle, GameMap map) {
  final roadId = battle.roadId;
  if (roadId == null) return map.province(battle.provinceId).city;
  final road = map.road(roadId);
  return pointOnRoad(road, road.provinceA, battle.atKm);
}

/// The point [km] along [road] from [fromProvinceId]'s city, in km.
Point pointOnRoad(Road road, String fromProvinceId, double km) {
  // The road's points, starting from that city.
  final points = _pointsFrom(road, fromProvinceId);

  // Walk the segments until the distance is used up.
  var left = km;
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
/// destination, or to its stop on the last road. Just its position when it
/// is not moving.
List<Point> routeOf(Army army, GameMap map) {
  final route = [positionOf(army, map)];
  if (!army.moving) return route;
  final stop = army.stopKm == null ? null : stopProgress(army, map);

  // The bends of the current road that are still ahead of the army.
  final road = map.road(army.roadId!);
  final last = army.path.isEmpty;
  route.addAll(
    _stretch(
      road,
      army.provinceId,
      army.progress * road.length,
      last && stop != null ? stop * road.length : null,
    ),
  );

  // Then each road of the path, walked from the city it starts at.
  var at = road.otherEnd(army.provinceId);
  for (final (i, id) in army.path.indexed) {
    final next = map.road(id);
    final isLast = i == army.path.length - 1;
    route.addAll(
      _stretch(next, at, 0, isLast && stop != null ? stop * next.length : null),
    );
    at = next.otherEnd(at);
  }
  return route;
}

/// The points of [army]'s whole planned route, in km: [routeOf] its
/// current route, then each leg on to its stops, in turn. Just its
/// position when it is not moving.
List<Point> plannedRouteOf(Army army, GameState state, GameMap map) {
  final [first, ...rest] = legsOf(army, state, map);
  return [
    ...routeOf(first, map),
    for (final leg in rest)
      if (leg.moving) ...routeOf(leg, map).skip(1),
  ];
}

/// [army] at the end of its whole planned route, its last stop; as it is
/// when it is not moving.
Army plannedEndOf(Army army, GameState state, GameMap map) {
  final last = legsOf(army, state, map).last;
  return last.moving ? atRouteEnd(last, map) : last;
}

/// Story days until [army] reaches the end of its whole planned route, its
/// last stop: [daysToArrive] for each of its [legsOf].
double plannedDaysToArrive(Army army, GameState state, GameMap map) => legsOf(
  army,
  state,
  map,
).fold(0.0, (days, leg) => days + daysToArrive(leg, state, map));

/// [army] as it is, then, if it is marching, the army as it will set off
/// on each leg to its stops, in turn (with no stops of its own), with the
/// roads held as they are in [state].
List<Army> legsOf(Army army, GameState state, GameMap map) {
  final legs = [army];
  if (!army.moving) return legs;
  for (final stop in army.waypoints) {
    // Still on its train there, if it arrives on one.
    final train = arrivalTrain(legs.last, state, map);
    final end = atRouteEnd(
      legs.last,
      map,
    ).copyWith(waypoints: const []).withTrain(train == null ? null : 0, train);
    final leg = routeTo(end, state, map, stop);
    if (leg == null) break;
    legs.add(leg);
  }
  return legs;
}

/// Where [stop] is on the map, in km: its city, or its spot on its road.
Point waypointSpot(Waypoint stop, GameMap map) => switch (stop) {
  Waypoint(:final provinceId?) => map.province(provinceId).city,
  Waypoint(:final roadId?, :final km?) => pointOnRoad(
    map.road(roadId),
    map.road(roadId).provinceA,
    km,
  ),
  _ => throw ArgumentError('Empty waypoint'),
};

/// The bends of [road], walked from [from]'s city, that come after
/// [afterKm] along it, up to [untilKm] (null: to the far city), which ends
/// the list exactly.
List<Point> _stretch(Road road, String from, double afterKm, double? untilKm) {
  final points = _pointsFrom(road, from);
  final stretch = <Point>[];
  var along = 0.0;
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1];
    final b = points[i];
    final segment = a.distanceTo(b);
    final end = along + segment;
    if (untilKm != null && untilKm <= end) {
      final t = segment == 0 ? 0.0 : (untilKm - along) / segment;
      return [...stretch, Point(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)];
    }
    if (end > afterKm) stretch.add(b);
    along = end;
  }
  return stretch;
}

/// [road]'s points, starting at [provinceId]'s city.
List<Point> _pointsFrom(Road road, String provinceId) =>
    road.provinceA == provinceId ? road.points : road.points.reversed.toList();
