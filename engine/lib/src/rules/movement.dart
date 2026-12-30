import 'dart:math' as math;

import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'guns.dart';
import 'orders.dart';
import 'pathfinding.dart';
import 'road_control.dart';

/// Marching speed of each unit type on a normal road its owner holds, in km
/// per story day.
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

/// Where the spot [progress] (0–1) along [road] from [fromProvinceId]'s
/// city is, in km from the road's provinceA end.
double kmFromA(Road road, String fromProvinceId, double progress) =>
    (fromProvinceId == road.provinceA ? progress : 1 - progress) * road.length;

/// What the rest of its road costs [army], up to its stop if it has one
/// there (see [roadCost]).
double _costOnRoad(Army army, GameState state, GameMap map) {
  final road = map.road(army.roadId!);
  final until = army.path.isEmpty ? stopProgress(army, map) : 1.0;
  return roadCost(
    state,
    road,
    army.ownerId,
    kmFromA(road, army.provinceId, army.progress),
    kmFromA(road, army.provinceId, until),
  );
}

/// Story days until [army] leaves its road, or stops on it; infinity if it
/// isn't moving.
double daysOnRoad(Army army, GameState state, GameMap map) => army.moving
    ? _costOnRoad(army, state, map) / armySpeed(army)
    : double.infinity;

/// Story days until [army] reaches the end of its path (or its stop on the
/// last road), with the roads held as they are now; 0 if not moving.
double daysToArrive(Army army, GameState state, GameMap map) {
  if (!army.moving) return 0;
  var cost = _costOnRoad(army, state, map);
  if (army.path.isNotEmpty) {
    cost += pathCost(
      state,
      map,
      army.ownerId,
      army.path.sublist(0, army.path.length - 1),
    );
    // Its last road, up to its stop.
    final last = map.road(army.path.last);
    final from = last.otherEnd(destinationOf(army, map));
    cost += roadCost(
      state,
      last,
      army.ownerId,
      kmFromA(last, from, 0),
      kmFromA(last, from, stopProgress(army, map)),
    );
  }
  return cost / armySpeed(army); // km at its full speed / (km/day) = days
}

/// [army] moved on along its road for a [cost] (see [roadCost]), at the
/// furthest to its end.
Army marchedOn(Army army, GameState state, GameMap map, double cost) {
  final road = map.road(army.roadId!);
  final towardB = army.provinceId == road.provinceA;
  final km = kmReached(
    state,
    road,
    army.ownerId,
    kmFromA(road, army.provinceId, army.progress),
    towardB: towardB,
    cost: cost,
  );
  return army.copyWith(
    progress: towardB ? km / road.length : 1 - km / road.length,
  );
}

/// [army], at the end of its route, set off toward its next stop by the
/// fastest way; stops it is already at, or can't reach, are skipped. With
/// no stop left, [army] as it is.
Army onToNextStop(Army army, GameState state, GameMap map) {
  while (army.waypoints.isNotEmpty) {
    final [stop, ...rest] = army.waypoints;
    army = army.copyWith(waypoints: rest);
    final leg = routeTo(army, state, map, stop);
    if (leg != null && leg.moving) return leg;
  }
  return army;
}

/// A stretch of [road] an army walked, in km from its provinceA end.
typedef Walked = ({Road road, double fromKm, double toKm});

/// Moves [army] for [elapsed] story time along its road, then along the roads
/// of its path, using the leftover time after each arrival. Reaching the end
/// of its route, it sets off toward its next stop, if it has one, but walks
/// that leg from the next call on. Returns the army
/// as it is at the end, the cities it entered on the way, in order, and the
/// stretches of road it walked: one up to each of those cities, then the
/// one it is on. The original army is left unchanged.
///
/// It marches slower on the stretches of road its owner doesn't hold in
/// [state] (see road_control.dart). What happens in those cities (capture,
/// later battles), and to the road it walked, is up to advance().
({Army army, List<String> entered, List<Walked> walked}) advanceArmy(
  Army army,
  GameState state,
  GameMap map,
  Duration elapsed,
) {
  final entered = <String>[];
  final walked = <Walked>[];
  ({Army army, List<String> entered, List<Walked> walked}) result(Army army) =>
      (army: army, entered: entered, walked: walked);
  void walk(Road road, Army from, double progress) => walked.add((
    road: road,
    fromKm: kmFromA(road, from.provinceId, from.progress),
    toKm: kmFromA(road, from.provinceId, progress),
  ));

  if (!army.moving || elapsed <= Duration.zero) return result(army);
  // What it can still march: the km it would do on its own roads (see
  // roadCost). Microseconds, not seconds: a frame at 1× is under a story
  // second, and inSeconds would round it down to 0.
  var left =
      armySpeed(army) * elapsed.inMicroseconds / Duration.microsecondsPerDay;

  while (army.moving && left > 0) {
    final road = map.road(army.roadId!);
    final cost = _costOnRoad(army, state, map);

    // Not enough time to reach its stop or the end: move partway.
    if (left < cost) {
      final moved = marchedOn(army, state, map, left);
      walk(road, army, moved.progress);
      return result(moved);
    }

    // Its last road, with a stop on it: halt there.
    if (army.path.isEmpty && army.stopKm != null) {
      final stop = stopProgress(army, map);
      walk(road, army, stop);
      final stopped = army
          .copyWith(progress: stop, moving: false)
          .withStop(null);
      return result(onToNextStop(stopped, state, map));
    }

    // Arrives: spend the time needed, enter the city at the other end.
    walk(road, army, 1);
    left -= cost;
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
      return result(onToNextStop(army, state, map));
    }
  }
  return result(army);
}
