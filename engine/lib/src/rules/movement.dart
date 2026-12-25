import 'dart:math' as math;

import '../model/game_map.dart';
import '../model/match_state.dart';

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

/// Returns [army] moved along [road] for [elapsed] story time.
/// Stops at the end of the road (progress 1); arriving there comes later.
Army advanceOnRoad(Army army, Road road, Duration elapsed) {
  if (!army.moving) return army;
  final days = elapsed.inSeconds / Duration.secondsPerDay;
  final km = days * armySpeed(army) * road.quality;
  final progress = math.min(1.0, army.progress + km / road.length);
  return army.copyWith(progress: progress);
}
