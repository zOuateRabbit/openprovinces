import 'dart:math' as math;

import '../model/game_map.dart';
import '../model/match_state.dart';
import 'guns.dart';
import 'orders.dart';
import 'pathfinding.dart';

/// Marching speed of each unit type on a normal road, in km per story day.
/// (placeholder; later read from the era file)
const unitSpeedsKmPerDay = {'infantry': 25.0};

/// How much faster an army on a forced march goes. (placeholder)
const forcedMarchSpeed = 1.5;

/// An army marches at the speed of its slowest unit type (its guns too, at
/// [gunSpeedKmPerDay]), times
/// [forcedMarchSpeed] on a forced march.
double armySpeed(Army army, [Map<String, double> speeds = unitSpeedsKmPerDay]) {
  var slowest = double.infinity;
  army.units.forEach((type, count) {
    if (count <= 0) return; // no troops of this type: it doesn't slow anyone
    final speed = speeds[type];
    if (speed == null) throw ArgumentError('Unknown unit type: $type');
    slowest = math.min(slowest, speed);
  });
  if (army.guns > 0) slowest = math.min(slowest, gunSpeedKmPerDay);
  return army.forcedMarch ? slowest * forcedMarchSpeed : slowest;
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

/// Where [army] stops on the last road of its route, as progress from the
/// end it enters that road by (0–1): 1 = the far end's city, when it has
/// no stop. For an army in a city with no route, 1.
double stopProgress(Army army, GameMap map) {
  final stopKm = army.stopKm;
  if (stopKm == null) return 1;
  final roads = [?army.roadId, ...army.path];
  if (roads.isEmpty) return 1;
  // The province it enters its last road from.
  var at = army.provinceId;
  for (final id in roads.take(roads.length - 1)) {
    at = map.road(id).otherEnd(at);
  }
  final last = map.road(roads.last);
  final km = stopKm.clamp(0.0, last.length);
  return at == last.provinceA ? km / last.length : 1 - km / last.length;
}

/// Story days until [army] leaves its road, or stops on it; infinity if it
/// isn't moving.
double daysOnRoad(Army army, GameMap map) {
  if (!army.moving) return double.infinity;
  final road = map.road(army.roadId!);
  final until = army.path.isEmpty ? stopProgress(army, map) : 1.0;
  final km = (until - army.progress) * road.length;
  return km / (armySpeed(army) * road.quality);
}

/// Story days until [army] reaches the end of its path (or its stop on the
/// last road); 0 if not moving.
double daysToArrive(Army army, GameMap map) {
  if (!army.moving) return 0;
  final road = map.road(army.roadId!);
  var cost =
      (1 - army.progress) * road.length / road.quality +
      pathCost(map, army.path);
  // The part of its last road it won't walk.
  final last = map.road(army.path.isEmpty ? road.id : army.path.last);
  cost -= (1 - stopProgress(army, map)) * last.length / last.quality;
  return cost / armySpeed(army); // (km / quality) / (km/day) = days
}

/// [army], at the end of its route, set off toward its next stop by the
/// fastest way; stops it is already at, or can't reach, are skipped. With
/// no stop left, [army] as it is.
Army onToNextStop(Army army, GameMap map) {
  while (army.waypoints.isNotEmpty) {
    final [stop, ...rest] = army.waypoints;
    army = army.copyWith(waypoints: rest);
    final leg = routeTo(army, map, stop);
    if (leg != null && leg.moving) return leg;
  }
  return army;
}

/// Moves [army] for [elapsed] story time along its road, then along the roads
/// of its path, using the leftover time after each arrival. Reaching the end
/// of its route, it sets off toward its next stop, if it has one, but walks
/// that leg from the next call on. Returns the army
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

    // Its last road, with a stop on it: halt there.
    if (army.path.isEmpty && army.stopKm != null) {
      final stop = stopProgress(army, map);
      final daysToStop = (stop - army.progress) * road.length / kmPerDay;
      if (days < daysToStop) {
        final progress = army.progress + days * kmPerDay / road.length;
        return (army: army.copyWith(progress: progress), entered: entered);
      }
      final stopped = army.copyWith(progress: stop, moving: false);
      return (
        army: onToNextStop(stopped.withStop(null), map),
        entered: entered,
      );
    }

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
    } else {
      // Arrived: its route is done. On to its next stop, if it has one:
      // that leg starts in the next slice, so what advance() does with the
      // cities entered here (a battle halting the army) keeps to this one.
      army = army.withStop(null);
      if (army.waypoints.isEmpty) break;
      return (army: onToNextStop(army, map), entered: entered);
    }
  }
  return (army: army, entered: entered);
}
