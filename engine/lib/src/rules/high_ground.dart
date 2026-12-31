import 'dart:math' as math;

import '../model/game_map.dart';
import '../model/match_state.dart';
import 'heights.dart';
import 'movement.dart';

/// How much better troops fight enemies below them, on a slope of
/// [steepSlope] or more; less steep, in proportion. (placeholder)
const highGroundBonus = 1.25;

/// The last km of a road before a city, whose average slope says whether
/// an army coming along it attacks uphill. (placeholder)
const approachKm = 2.0;

/// The bonus of troops [slope] percent above their enemy (none on the
/// same level, or below it).
double highGroundFactor(double slope) => slope <= 0
    ? 1
    : 1 + (highGroundBonus - 1) * math.min(slope / steepSlope, 1);

/// How steeply [roadId] climbs into [cityId]'s city, in percent, over its
/// last [approachKm]; below 0, it comes down into it. 0 for no road, or one
/// that doesn't lead there.
double approachSlope(GameMap map, String cityId, String? roadId) {
  if (roadId == null) return 0;
  final road = map.road(roadId);
  final km = math.min(approachKm, road.length);
  if (cityId == road.provinceA) return slopeBetween(road, km, 0);
  if (cityId == road.provinceB) {
    return slopeBetween(road, road.length - km, road.length);
  }
  return 0;
}

/// How many percent [army] stands above [enemy] on the road they are both
/// on (below 0: under it).
double slopeAbove(GameMap map, Army army, Army enemy) {
  final road = map.road(army.roadId!);
  return slopeBetween(
    road,
    kmFromA(road, enemy.provinceId, enemy.progress),
    kmFromA(road, army.provinceId, army.progress),
  );
}
