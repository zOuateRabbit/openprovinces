import 'dart:math' as math;

import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';
import 'movement.dart';

/// How fast a city's owner takes over its roads, in km per story day from
/// each city. (placeholder)
const roadControlKmPerDay = 5.0;

/// How fast an army marches on a stretch its owner doesn't hold (an
/// enemy's, or neutral), next to its speed on its own. (placeholder)
const foreignRoadSpeed = 0.8;

/// Stretches shorter than this are rounding leftovers: dropped.
const _tinyKm = 1e-9;

/// Who holds which stretch of [road], from its provinceA end to its
/// provinceB end. A road [state] doesn't have yet is as at a match's start:
/// all to the owner of both its cities, or half to each city's owner.
List<RoadStretch> stretchesOf(GameState state, Road road) =>
    state.roads[road.id] ?? _startingStretches(state, road);

List<RoadStretch> _startingStretches(GameState state, Road road) {
  final a = state.provinces[road.provinceA]!.ownerId;
  final b = state.provinces[road.provinceB]!.ownerId;
  return [
    if (a != b) RoadStretch(a, road.length / 2),
    RoadStretch(b, road.length),
  ];
}

/// Who holds [road] at [km] from its provinceA end (null: neutral). Where
/// two stretches meet, the one on the provinceA side.
String? roadOwnerAt(GameState state, Road road, double km) {
  final stretches = stretchesOf(state, road);
  for (final s in stretches) {
    if (km <= s.toKm) return s.ownerId;
  }
  return stretches.last.ownerId;
}

/// What marching [road] costs an army of [playerId]'s, from [fromKm] to
/// [toKm] (either way; in km from its provinceA end): the km it would march
/// on a normal road of its own in the same time. Divided by the army's
/// speed: the days it takes.
double roadCost(
  GameState state,
  Road road,
  String playerId,
  double fromKm,
  double toKm,
) {
  final low = math.min(fromKm, toKm);
  final high = math.max(fromKm, toKm);
  var cost = 0.0;
  var start = 0.0;
  for (final s in stretchesOf(state, road)) {
    final km = math.min(high, s.toKm) - math.max(low, start);
    if (km > 0) cost += km / _pace(road, s.ownerId == playerId);
    start = s.toKm;
  }
  return cost;
}

/// Where an army of [playerId]'s on [road] at [fromKm] gets to for a [cost]
/// (see [roadCost]), marching toward its provinceB end or the other; at the
/// furthest, that end. In km from its provinceA end.
double kmReached(
  GameState state,
  Road road,
  String playerId,
  double fromKm, {
  required bool towardB,
  required double cost,
}) {
  final end = towardB ? road.length : 0.0;
  var km = fromKm;
  var left = cost;
  while (km != end) {
    final ahead = paceAhead(state, road, playerId, km, towardB: towardB);
    final needed = (ahead.untilKm - km).abs() / ahead.pace;
    if (left < needed) {
      return towardB ? km + left * ahead.pace : km - left * ahead.pace;
    }
    left -= needed;
    km = ahead.untilKm;
  }
  return end;
}

/// The stretch an army of [playerId]'s on [road] at [km] has just ahead of
/// it, marching toward its provinceB end or the other: the share of its
/// speed it marches at there (the road's quality included), and where that
/// stretch ends.
({double pace, double untilKm}) paceAhead(
  GameState state,
  Road road,
  String playerId,
  double km, {
  required bool towardB,
}) {
  final stretches = stretchesOf(state, road);
  final last = stretches.length - 1;
  if (towardB) {
    // The first one that ends further on.
    var i = 0;
    while (i < last && stretches[i].toKm <= km + _tinyKm) {
      i++;
    }
    return (
      pace: _pace(road, stretches[i].ownerId == playerId),
      untilKm: i == last ? road.length : stretches[i].toKm,
    );
  }
  // The last one that starts before it.
  var i = last;
  while (i > 0 && stretches[i - 1].toKm >= km - _tinyKm) {
    i--;
  }
  return (
    pace: _pace(road, stretches[i].ownerId == playerId),
    untilKm: i == 0 ? 0 : stretches[i - 1].toKm,
  );
}

/// The share of its speed an army marches at on [road], on its owner's own
/// stretches or on others'.
double _pace(Road road, bool own) =>
    own ? road.quality : road.quality * foreignRoadSpeed;

/// [state] with every road's stretches in it: the ones missing, as at a
/// match's start. To call before a city changes hands, or its roads would
/// change with it.
GameState withRoadControl(GameState state, GameMap map) {
  if (map.roads.every((r) => state.roads.containsKey(r.id))) return state;
  return state.copyWith(
    roads: {for (final r in map.roads) r.id: stretchesOf(state, r)},
  );
}

/// Whether [army] takes the road it marches along, and holds the line where
/// it stands: not once broken (in flight), or with no men left.
bool holdsRoads(Army army) =>
    army.morale >= breakMorale && troopCount(army.units) > 0;

/// [state] after [army] marched along [road] from [fromKm] to [toKm] (in km
/// from its provinceA end): that stretch is its owner's now, if it
/// [holdsRoads].
GameState takeRoad(
  GameState state,
  Road road,
  Army army,
  double fromKm,
  double toKm,
) {
  if (!holdsRoads(army)) return state;
  final before = stretchesOf(state, road);
  final after = _taken(
    before,
    army.ownerId,
    math.min(fromKm, toKm),
    math.max(fromKm, toKm),
  );
  if (identical(after, before)) return state;
  return state.copyWith(roads: {...state.roads, road.id: after});
}

/// [stretches] once [owner] holds from [low] to [high] km. The same list if
/// nothing changes.
List<RoadStretch> _taken(
  List<RoadStretch> stretches,
  String owner,
  double low,
  double high,
) {
  final before = <RoadStretch>[];
  final after = <RoadStretch>[];
  var changes = false;
  var start = 0.0;
  for (final s in stretches) {
    if (start < low) {
      before.add(RoadStretch(s.ownerId, math.min(s.toKm, low)));
    }
    if (s.toKm > high) after.add(s);
    final km = math.min(s.toKm, high) - math.max(start, low);
    changes = changes || (s.ownerId != owner && km > _tinyKm);
    start = s.toKm;
  }
  if (!changes) return stretches;
  return _merged([...before, RoadStretch(owner, high), ...after]);
}

/// [state] with the line of every road battle at its spot: each of the two
/// armies that met there holds the road up to it, while it fights.
GameState holdRoadBattles(GameState state, GameMap map) {
  var next = state;
  for (final battle in state.battles) {
    if (battle.roadId == null) continue;
    final road = map.road(battle.roadId!);
    for (final army in state.armies) {
      if (!battle.armyIds.take(2).contains(army.id)) continue;
      if (battleOf(state, army)?.id != battle.id) continue; // left it
      next = takeRoad(
        next,
        road,
        army,
        kmFromA(road, army.provinceId, army.progress),
        battle.atKm,
      );
    }
  }
  return next;
}

/// [state] after [elapsed] story time of cities taking over their roads:
/// each city's owner (neutral ones too) spreads from it at
/// [roadControlKmPerDay], up to the other city if it is theirs too, else up
/// to the middle; never past another side's army (one that [holdsRoads]) on
/// the road or in the city at its end, nor past a battle on it.
GameState spreadRoadControl(GameState state, GameMap map, Duration elapsed) {
  final km =
      roadControlKmPerDay *
      elapsed.inMicroseconds /
      Duration.microsecondsPerDay;
  final barriers = <String, List<_Barrier>>{};
  void add(String? ownerId, Road road, double km) =>
      (barriers[road.id] ??= []).add((ownerId: ownerId, km: km));
  for (final army in state.armies) {
    if (!holdsRoads(army)) continue;
    final at = army.provinceId;
    if (army.roadId != null) {
      final road = map.road(army.roadId!);
      add(army.ownerId, road, kmFromA(road, at, army.progress));
    } else {
      // In a city: at the end of each of its roads.
      for (final road in map.roadsOf(at)) {
        add(army.ownerId, road, kmFromA(road, at, 0));
      }
    }
  }
  for (final battle in state.battles) {
    if (battle.roadId == null) continue;
    add(null, map.road(battle.roadId!), battle.atKm);
  }
  var changed = false;
  final roads = <String, List<RoadStretch>>{};
  for (final road in map.roads) {
    final before = stretchesOf(state, road);
    final after = _spread(
      before,
      road.length,
      state.provinces[road.provinceA]!.ownerId,
      state.provinces[road.provinceB]!.ownerId,
      km,
      barriers[road.id] ?? const [],
    );
    roads[road.id] = after;
    changed = changed || !identical(after, before);
  }
  return changed ? state.copyWith(roads: roads) : state;
}

/// A spot on a road, in km from its provinceA end, that only [ownerId]'s
/// cities spread past (null, a battle: nobody's).
typedef _Barrier = ({String? ownerId, double km});

/// [stretches] of a road of [length] km once [a] has taken [km] more of it
/// from its provinceA end, and [b] from the other, neither past
/// [barriers] that aren't theirs. The same list if nothing changes.
List<RoadStretch> _spread(
  List<RoadStretch> stretches,
  double length,
  String? a,
  String? b,
  double km,
  List<_Barrier> barriers,
) {
  // How far from their own end a side can spread.
  double limitOf(String? owner, double Function(double km) fromEnd) => [
    a == b ? length : length / 2,
    for (final x in barriers)
      if (x.ownerId == null || x.ownerId != owner) fromEnd(x.km),
  ].reduce(math.min);

  final fromA = _spreadFromStart(stretches, a, limitOf(a, (km) => km), km);
  // The other end: the same, seen from there.
  final seenFromB = _reversed(fromA, length);
  final limitB = limitOf(b, (km) => length - km);
  final fromB = _spreadFromStart(seenFromB, b, limitB, km);
  return identical(fromB, seenFromB) ? fromA : _reversed(fromB, length);
}

/// [stretches] once [owner] has taken [km] of what others hold, nearest to
/// the start first, no further than [limit]. The same list if nothing
/// changes.
List<RoadStretch> _spreadFromStart(
  List<RoadStretch> stretches,
  String? owner,
  double limit,
  double km,
) {
  var left = km;
  var start = 0.0;
  final taken = <RoadStretch>[];
  for (final s in stretches) {
    if (s.ownerId != owner && left > 0 && start < limit) {
      final to = math.min(start + left, math.min(s.toKm, limit));
      left -= to - start;
      taken.add(RoadStretch(owner, to));
    }
    taken.add(s);
    start = s.toKm;
  }
  return taken.length == stretches.length ? stretches : _merged(taken);
}

/// [stretches] seen from the road's other end.
List<RoadStretch> _reversed(List<RoadStretch> stretches, double length) => [
  for (var i = stretches.length - 1; i >= 0; i--)
    RoadStretch(
      stretches[i].ownerId,
      i == 0 ? length : length - stretches[i - 1].toKm,
    ),
];

/// [stretches] without the empty ones, and with neighbours of the same
/// owner made one.
List<RoadStretch> _merged(List<RoadStretch> stretches) {
  final merged = <RoadStretch>[];
  var start = 0.0;
  for (final s in stretches) {
    if (s.toKm - start <= _tinyKm) continue;
    if (merged.isNotEmpty && merged.last.ownerId == s.ownerId) {
      merged.removeLast();
    }
    merged.add(s);
    start = s.toKm;
  }
  return merged;
}
