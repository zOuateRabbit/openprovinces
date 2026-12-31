import 'dart:math' as math;

import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'guns.dart';
import 'orders.dart';
import 'trains.dart';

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

/// Story days until [army] leaves its road, or stops on it; infinity if it
/// isn't moving.
double daysOnRoad(Army army, GameState state, GameMap map) =>
    army.moving ? daysOf(marchSteps(army, state, map).first) : double.infinity;

/// Story days until [army] reaches the end of its path (or its stop on the
/// last road), on foot or by train, with the roads as they are now; 0 if
/// not moving.
double daysToArrive(Army army, GameState state, GameMap map) =>
    daysOf(marchSteps(army, state, map).expand((road) => road));

/// [army] after [days] more story days along its road (boarding a train
/// and riding it included), at the furthest to its end.
Army marchedOn(Army army, GameState state, GameMap map, double days) =>
    _marched(
      army,
      map.road(army.roadId!),
      marchSteps(army, state, map).first,
      days,
    );

/// [army] after [days] of [steps] along [road].
Army _marched(Army army, Road road, List<MarchStep> steps, double days) {
  var km = 0.0;
  var train = army.train;
  RailGauge? gauge = army.trainGauge;
  var left = days;
  for (final step in steps) {
    final spent = math.min(left, step.days);
    km += step.kmPerDay * spent;
    final boarding = step.train;
    gauge = step.gauge;
    train = boarding == null ? null : math.max(0.0, boarding - spent);
    left -= spent;
    if (left <= 0) break;
  }
  return army
      .copyWith(progress: math.min(1.0, army.progress + km / road.length))
      .withTrain(train, gauge);
}

/// [army], at the end of its route, set off toward its next stop by the
/// fastest way; stops it is already at, or can't reach, are skipped. With
/// no stop left, [army] as it is. On a train, it can stay on it; if it
/// goes nowhere, it gets off.
Army onToNextStop(Army army, GameState state, GameMap map) {
  while (army.waypoints.isNotEmpty) {
    final [stop, ...rest] = army.waypoints;
    army = army.copyWith(waypoints: rest);
    final leg = routeTo(army, state, map, stop);
    if (leg != null && leg.moving) return leg;
  }
  return army.withTrain(null);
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
/// [state] (see road_control.dart), and goes by train where that is faster
/// (see trains.dart). What happens in those cities (capture, later battles),
/// and to the road it walked, is up to advance().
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
  // The story days it can still march. Microseconds, not seconds: a frame
  // at 1× is under a story second, and inSeconds would round it down to 0.
  var left = elapsed.inMicroseconds / Duration.microsecondsPerDay;

  // Road by road, as long as there is time left.
  for (final steps in marchSteps(army, state, map)) {
    if (left <= 0) break;
    final road = map.road(army.roadId!);
    final days = daysOf(steps);

    // Not enough time to reach its stop or the end: move partway.
    if (left < days) {
      final moved = _marched(army, road, steps, left);
      walk(road, army, moved.progress);
      return result(moved);
    }
    // Still on the train at the end of this road?
    final train = steps.isEmpty ? army.train : steps.last.train;
    final gauge = steps.lastOrNull?.gauge;

    // Its last road, with a stop on it: halt there.
    if (army.path.isEmpty && army.stopKm != null) {
      final stop = stopProgress(army, map);
      walk(road, army, stop);
      final stopped = army
          .copyWith(progress: stop, moving: false)
          .withStop(null)
          .withTrain(train, gauge);
      return result(onToNextStop(stopped, state, map));
    }

    // Arrives: spend the time needed, enter the city at the other end.
    walk(road, army, 1);
    left -= days;
    final rest = army.path; // read it now: enterCity() empties the path
    army = army.enterCity(road.otherEnd(army.provinceId));
    entered.add(army.provinceId);

    // More roads to take? Start the next one and loop with the time left.
    if (rest.isNotEmpty) {
      army = army
          .startRoad(rest.first, rest.sublist(1))
          .withTrain(train, gauge);
    } else {
      // Arrived: its route is done. On to its next stop, if it has one:
      // that leg starts in the next slice, so what advance() does with the
      // cities entered here (a battle halting the army) keeps to this one.
      army = army.withStop(null);
      if (army.waypoints.isEmpty) break;
      return result(onToNextStop(army.withTrain(train, gauge), state, map));
    }
  }
  return result(army);
}
