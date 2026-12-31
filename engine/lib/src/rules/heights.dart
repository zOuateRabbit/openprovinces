import 'dart:math' as math;

import '../model/game_map.dart';

/// The slope, in percent (metres climbed per 100 m), from which height
/// counts in full; below, in proportion. (placeholder)
const steepSlope = 4.0;

/// The share of its speed an army keeps climbing a slope of [steepSlope]
/// or more. (placeholder)
const steepPace = 0.5;

/// The share of its speed an army marches at on a [slope] seen the way it
/// goes: less uphill, all of it on the flat and downhill. (Trains don't
/// slow down: a railway climbs gently.)
double climbPace(double slope) =>
    slope <= 0 ? 1 : 1 - (1 - steepPace) * math.min(slope / steepSlope, 1);

/// The slope of [road] at [km] from its provinceA end, going toward its
/// provinceB end ([towardB]) or the other way.
double slopeAt(Road road, double km, {required bool towardB}) {
  final slopes = road.slopes;
  if (slopes.isEmpty) return 0;
  final slope = slopes
      .firstWhere((s) => km <= s.toKm, orElse: () => slopes.last)
      .slope;
  return towardB ? slope : -slope;
}

/// The metres climbed in all along [road] from [from]'s city to the other;
/// what it goes down again isn't taken off.
double metresClimbed(Road road, {required String from}) {
  final towardB = from == road.provinceA;
  return road.slopes.fold(0.0, (metres, s) {
    final slope = towardB ? s.slope : -s.slope;
    return metres + math.max(0, slope) / 100 * (s.toKm - s.fromKm) * 1000;
  });
}

/// The story days to march all of [road] from [from]'s city at [kmPerDay],
/// its quality and its slopes counted, held by its owner all along.
double daysToMarch(Road road, double kmPerDay, {required String from}) {
  final towardB = from == road.provinceA;
  return road.slopes.fold(0.0, (days, s) {
    final pace = climbPace(towardB ? s.slope : -s.slope);
    return days + (s.toKm - s.fromKm) / (kmPerDay * road.quality * pace);
  });
}
