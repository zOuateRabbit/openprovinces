import 'dart:math' as math;

import '../model/game_map.dart';
import '../model/match_state.dart';
import 'pathfinding.dart';

/// Marching speed of each unit type on a normal road, in km per story day.
/// (placeholder; later read from the era file)
const unitSpeedsKmPerDay = {'infantry': 25.0};

/// An army marches at the speed of its slowest unit type.
double armySpeed(Army army, [Map<String, double> speeds = unitSpeedsKmPerDay]) {
  var slowest = double.infinity;
  army.units.forEach((type, count) {
    if (count <= 0) return; // no troops of this type: it doesn't slow anyone
    final speed = speeds[type];
    if (speed == null) throw ArgumentError('Unknown unit type: $type');
    slowest = math.min(slowest, speed);
  });
  return slowest;
}

/// The province [army] is heading for: the far end of its last road. For an
/// army in a city, the end of the route it kept (stopped by a battle on its
/// way), or that city itself.
String destinationOf(Army army, GameMap map) {
  final roadId = army.roadId;
  // In a city, its kept route (if any) starts there.
  var at = roadId == null
      ? army.provinceId
      : map.road(roadId).otherEnd(army.provinceId);
  for (final id in army.path) {
    at = map.road(id).otherEnd(at);
  }
  return at;
}

/// Story days until [army] reaches the end of its path; 0 if not moving.
double daysToArrive(Army army, GameMap map) {
  if (!army.moving) return 0;
  final road = map.road(army.roadId!);
  final cost =
      (1 - army.progress) * road.length / road.quality +
      pathCost(map, army.path);
  return cost / armySpeed(army); // (km / quality) / (km/day) = days
}

/// Moves [army] for [elapsed] story time along its road, then along the roads
/// of its path, using the leftover time after each arrival. Returns the army
/// as it is at the end, and the cities it entered on the way, in order. The
/// original army is left unchanged.
///
/// What happens in those cities (capture, later battles) is up to advance().
({Army army, List<String> entered}) advanceArmy(
  Army army,
  GameMap map,
  Duration elapsed,
) {
  final entered = <String>[];
  // Time left to use, in days. Microseconds, not seconds: a frame at 1× is
  // under a story second, and inSeconds would round it down to 0.
  var days = elapsed.inMicroseconds / Duration.microsecondsPerDay;

  while (army.moving && days > 0) {
    final road = map.road(army.roadId!);
    final kmPerDay = armySpeed(army) * road.quality;
    final daysToEnd = (1 - army.progress) * road.length / kmPerDay;

    if (days < daysToEnd) {
      // Not enough time to arrive: move partway and stop here.
      final progress = army.progress + days * kmPerDay / road.length;
      return (army: army.copyWith(progress: progress), entered: entered);
    }

    // Arrives: spend the time needed, enter the city at the other end.
    days -= daysToEnd;
    final rest = army.path; // read it now: enterCity() empties the path
    army = army.enterCity(road.otherEnd(army.provinceId));
    entered.add(army.provinceId);

    // More roads to take? Start the next one and loop with the time left.
    if (rest.isNotEmpty) {
      final next = map.road(rest.first);
      if (!next.touches(army.provinceId)) {
        throw StateError(
          'Army ${army.id}: road ${next.id} does not start at '
          '${army.provinceId}',
        );
      }
      army = army.startRoad(next.id, rest.sublist(1));
    }
  }
  return (army: army, entered: entered);
}
