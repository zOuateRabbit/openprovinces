import 'dart:math';

import '../model/events.dart';
import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';
import 'movement.dart';
import 'road_control.dart';
import 'trains.dart';

/// How far an army of [men] reaches along a road, in km: two enemy armies
/// on the same road meet when they are no further apart than their reaches
/// added up. Grows slowly with size: 1k men 0.8 km, 10k 1.5 km, 100k
/// 2.5 km. *(placeholder)*
double roadReachKm(int men) => 0.5 + log(1 + men / 1000) / ln10;

/// How close an enemy coming up behind a broken army must get to catch it,
/// in km. (Not its reach: the winner of a battle starts within reach of the
/// army it broke, and would never let it go.)
const catchUpKm = 0.1;

/// [state] with the road battles that start or grow within the next
/// [elapsed] story time, each at the exact moment it happens, in time order:
/// - two enemy armies on the same road **meet** when they come within
///   reach of each other: both stop there (moved on to that moment) and a
///   battle starts halfway between them;
/// - any army on a battle's road, friend or enemy, **joins** it when the
///   battle's spot comes within its own reach: it stops there and fights.
///
/// Run before the armies march: an army entering a road during [elapsed] is
/// only seen at the next run. Armies already in a battle meet and join no
/// one. Armies already within reach meet or join at once, unless moving
/// apart (pulled out, or turned back).
///
/// A broken army (see [isBroken]) looks for no fight, but can't pass through
/// an enemy: it meets one in its way like any other army, and one behind it
/// that catches up ([catchUpKm]); it joins a battle only if an enemy in it
/// is in its way. It is then cornered: it fights to the end. Two broken
/// enemies avoid each other.
GameState meetOnRoads(GameState state, GameMap map, Duration elapsed) {
  final days = elapsed.inMicroseconds / Duration.microsecondsPerDay;
  var next = state;
  while (true) {
    final free = [
      for (final a in next.armies)
        if (a.roadId != null &&
            troopCount(a.units) > 0 &&
            battleOf(next, a) == null)
          a,
    ];
    // The first in time; on a tie, meetings first, then list order.
    ({Army a, Army? b, Battle? battle, double inDays})? first;
    void consider(Army a, Army? b, Battle? battle, double? t) {
      if (t != null && (first == null || t < first!.inDays)) {
        first = (a: a, b: b, battle: battle, inDays: t);
      }
    }

    for (final (i, a) in free.indexed) {
      for (final b in free.skip(i + 1)) {
        if (a.roadId != b.roadId || a.ownerId == b.ownerId) continue;
        consider(a, b, null, _meetingIn(next, a, b, map, days));
      }
    }
    for (final battle in next.battles) {
      if (battle.roadId == null) continue;
      for (final a in free) {
        if (a.roadId != battle.roadId) continue;
        consider(a, null, battle, _joiningIn(next, a, battle, map, days));
      }
    }
    final found = first;
    if (found == null) return next;
    next = found.battle == null
        ? _meet(next, map, found.a, found.b!, found.inDays)
        : _join(next, map, found.a, found.battle!, found.inDays);
  }
}

/// In how many story days enemies [a] and [b] come within reach of each
/// other on their road, if it is within [days]; null if they don't.
double? _meetingIn(GameState state, Army a, Army b, GameMap map, double days) {
  if (isBroken(a) && isBroken(b)) return null; // they avoid each other
  final road = map.road(a.roadId!);
  final chased =
      _runsFrom(a, _kmFromA(b, road), road) ||
      _runsFrom(b, _kmFromA(a, road), road);
  return _reachedIn(
    state,
    map,
    road,
    a,
    b,
    _kmFromA(b, road),
    reach: chased
        ? catchUpKm
        : roadReachKm(troopCount(a.units)) + roadReachKm(troopCount(b.units)),
    limit: [
      days,
      daysOnRoad(a, state, map),
      daysOnRoad(b, state, map),
    ].reduce(min),
  );
}

/// Whether [army] is broken and on the march, with [km] (from [road]'s
/// provinceA end) behind it.
bool _runsFrom(Army army, double km, Road road) =>
    isBroken(army) && army.moving && !_isAhead(army, km, road);

/// Whether [km] (from [road]'s provinceA end) is ahead of [army] on its way
/// along [road].
bool _isAhead(Army army, double km, Road road) =>
    army.provinceId == road.provinceA
    ? km > _kmFromA(army, road)
    : km < _kmFromA(army, road);

/// Where the first enemy in broken [army]'s way among those fighting in road
/// [battle] stands, in km from [road]'s provinceA end; null if there is none.
double? _enemyInWay(GameState state, Army army, Battle battle, Road road) {
  if (!army.moving) return null;
  final ahead = [
    for (final e in state.armies)
      if (e.ownerId != army.ownerId && battleOf(state, e)?.id == battle.id)
        if (_isAhead(army, _kmFromA(e, road), road)) _kmFromA(e, road),
  ];
  if (ahead.isEmpty) return null;
  return ahead.reduce(army.provinceId == road.provinceA ? min : max);
}

/// In how many story days road [battle]'s spot (for a broken army: the first
/// enemy in its way there) comes within [army]'s reach, if it is within
/// [days]; null if it doesn't.
double? _joiningIn(
  GameState state,
  Army army,
  Battle battle,
  GameMap map,
  double days,
) {
  final road = map.road(army.roadId!);
  final km = isBroken(army)
      ? _enemyInWay(state, army, battle, road)
      : battle.atKm;
  if (km == null) return null;
  return _reachedIn(
    state,
    map,
    road,
    army,
    null, // the armies fighting there don't move
    km,
    reach: roadReachKm(troopCount(army.units)),
    limit: min(days, daysOnRoad(army, state, map)),
  );
}

/// In how many story days [army] and [other], which is at [otherKm] on the
/// same [road] (null: a spot there), are [reach] km apart or less, if
/// within [limit] days; null if not. Their speeds change along the road
/// (whose it is, boarding a train, riding it), so it is looked for from one
/// change to the next.
double? _reachedIn(
  GameState state,
  GameMap map,
  Road road,
  Army army,
  Army? other,
  double otherKm, {
  required double reach,
  required double limit,
}) {
  final a = _speeds(state, map, army, road);
  final b = _speeds(state, map, other, road);
  var km = _kmFromA(army, road);
  var at = 0.0;
  while (true) {
    final nowA = a.firstWhere((s) => s.untilDays > at);
    final nowB = b.firstWhere((s) => s.untilDays > at);
    final until = [limit, nowA.untilDays, nowB.untilDays].reduce(min);
    final t = _withinIn(
      gap: otherKm - km,
      closing: nowB.kmPerDay - nowA.kmPerDay,
      reach: reach,
      limit: until - at,
    );
    if (t != null) return at + t;
    if (until >= limit) return null;
    km += nowA.kmPerDay * (until - at);
    otherKm += nowB.kmPerDay * (until - at);
    at = until;
  }
}

/// [army]'s speeds along the rest of [road], in turn: in km per story day
/// toward its provinceB end (negative toward provinceA), each until so many
/// days from now. The last, 0 forever: arrived, not moving, or no army.
List<({double kmPerDay, double untilDays})> _speeds(
  GameState state,
  GameMap map,
  Army? army,
  Road road,
) {
  final speeds = <({double kmPerDay, double untilDays})>[];
  if (army != null && army.moving) {
    final way = army.provinceId == road.provinceA ? 1 : -1;
    var at = 0.0;
    for (final step in marchSteps(army, state, map).first) {
      at += step.days;
      speeds.add((kmPerDay: step.kmPerDay * way, untilDays: at));
    }
  }
  return [...speeds, (kmPerDay: 0, untilDays: double.infinity)];
}

/// In how many story days a [gap] (km, signed) that changes by [closing]
/// km a day is down to [reach] or less, if within [limit] days; null if
/// not. Already within reach: now (0), unless it is growing.
double? _withinIn({
  required double gap,
  required double closing,
  required double reach,
  required double limit,
}) {
  if (gap.abs() <= reach) {
    return gap * closing > 0 ? null : 0; // moving apart: no
  }
  if (closing == 0) return null;
  // When the gap is down to the reach, on whichever side it is.
  final t = ((gap > 0 ? reach : -reach) - gap) / closing;
  return t > 0 && t <= limit ? t : null;
}

/// Where [army] is on [road], in km from its provinceA end.
double _kmFromA(Army army, Road road) =>
    kmFromA(road, army.provinceId, army.progress);

/// [x] moved on along its road for [inDays] story days (if it was
/// marching), and stopped there.
Army _stopped(GameState state, GameMap map, Army x, double inDays) =>
    x.moving ? marchedOn(x, state, map, inDays).copyWith(moving: false) : x;

/// [state] with the road between where an army was ([before]) and where it
/// has stopped ([after]) its owner's (see [takeRoad]).
GameState _walked(GameState state, GameMap map, Army before, Army after) {
  final road = map.road(before.roadId!);
  return takeRoad(
    state,
    road,
    before,
    _kmFromA(before, road),
    _kmFromA(after, road),
  );
}

/// The story time [inDays] story days after [state]'s.
DateTime _timeIn(GameState state, double inDays) => state.gameTime.add(
  Duration(microseconds: (inDays * Duration.microsecondsPerDay).round()),
);

/// [state] with [army] joining road [battle] [inDays] story days from now:
/// moved on to that moment and stopped, one of the battle's armies (one
/// that marches on afterwards if it was marching). The battle's hour is
/// planned again from that moment, with it.
GameState _join(
  GameState state,
  GameMap map,
  Army army,
  Battle battle,
  double inDays,
) {
  final at = _timeIn(state, inDays);
  final joined = battle.copyWith(
    armyIds: [...battle.armyIds, army.id],
    haltedIds: [...battle.haltedIds, if (army.moving) army.id],
    corneredIds: [...battle.corneredIds, if (isBroken(army)) army.id],
    nextStepAt: at.isBefore(battle.nextStepAt) ? at : battle.nextStepAt,
  );
  final stopped = _stopped(state, map, army, inDays);
  return _walked(state, map, army, stopped).copyWith(
    armies: [for (final x in state.armies) x.id == army.id ? stopped : x],
    battles: [for (final b in state.battles) b.id == battle.id ? joined : b],
  );
}

/// [state] with [a] and [b] meeting [inDays] story days from now: both
/// moved on to that moment and stopped, and a battle started between them.
GameState _meet(GameState state, GameMap map, Army a, Army b, double inDays) {
  final road = map.road(a.roadId!);
  final at = _timeIn(state, inDays);
  final sa = _stopped(state, map, a, inDays);
  final sb = _stopped(state, map, b, inDays);
  final atKm = (_kmFromA(sa, road) + _kmFromA(sb, road)) / 2;
  final battle = Battle(
    id: 'road:${a.id}:${b.id}',
    number: state.nextBattleNumber,
    provinceId: atKm <= road.length / 2 ? road.provinceA : road.provinceB,
    roadId: road.id,
    atKm: atKm,
    armyIds: [a.id, b.id],
    haltedIds: [
      for (final x in [a, b])
        if (x.moving) x.id,
    ],
    corneredIds: [
      for (final x in [a, b])
        if (isBroken(x)) x.id,
    ],
    startedAt: at,
    nextStepAt: at,
    dayEndsAt: nextMidnight(at),
  );
  return _walked(_walked(state, map, a, sa), map, b, sb)
      .copyWith(
        armies: [
          for (final x in state.armies)
            x.id == a.id
                ? sa
                : x.id == b.id
                ? sb
                : x,
        ],
        battles: [...state.battles, battle],
        nextBattleNumber: state.nextBattleNumber + 1,
      )
      .withEvents([
        BattleStarted(
          at,
          battle.provinceId,
          [a.ownerId, b.ownerId],
          roadId: road.id,
          battleNumber: battle.number,
        ),
      ]);
}
