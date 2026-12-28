import 'dart:math';

import '../model/events.dart';
import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';
import 'movement.dart';

/// How far an army of [men] reaches along a road, in km: two enemy armies
/// on the same road meet when they are no further apart than their reaches
/// added up. Grows slowly with size: 1k men 0.8 km, 10k 1.5 km, 100k
/// 2.5 km. *(placeholder)*
double roadReachKm(int men) => 0.5 + log(1 + men / 1000) / ln10;

/// [state] with the road battles that start or grow within the next
/// [elapsed] story time, each at the exact moment it happens, in time order:
/// - two enemy armies on the same road **meet** when they come within
///   reach of each other: both stop there (moved on to that moment) and a
///   battle starts halfway between them;
/// - any army on a battle's road, friend or enemy, **joins** it when the
///   battle's spot comes within its own reach: it stops there and fights.
///
/// Run before the armies march: an army entering a road during [elapsed] is
/// only seen at the next run. Armies already in a battle, or broken (morale
/// under [breakMorale]), meet and join no one. Armies already within reach
/// meet or join at once, unless moving apart (pulled out, or turned back).
GameState meetOnRoads(GameState state, GameMap map, Duration elapsed) {
  final days = elapsed.inMicroseconds / Duration.microsecondsPerDay;
  var next = state;
  while (true) {
    final free = [
      for (final a in next.armies)
        if (a.roadId != null &&
            a.morale >= breakMorale &&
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
        consider(a, b, null, _meetingIn(a, b, map, days));
      }
    }
    for (final battle in next.battles) {
      if (battle.roadId == null) continue;
      for (final a in free) {
        if (a.roadId != battle.roadId) continue;
        consider(a, null, battle, _joiningIn(a, battle, map, days));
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
/// other on their road, if it is within [days]; null if they don't. Each
/// marches at a steady speed until it leaves the road or stops.
double? _meetingIn(Army a, Army b, GameMap map, double days) {
  final road = map.road(a.roadId!);
  return _withinIn(
    gap: _kmFromA(b, road) - _kmFromA(a, road),
    closing: _kmPerDay(b, road) - _kmPerDay(a, road),
    reach: roadReachKm(troopCount(a.units)) + roadReachKm(troopCount(b.units)),
    limit: [days, daysOnRoad(a, map), daysOnRoad(b, map)].reduce(min),
  );
}

/// In how many story days road [battle]'s spot comes within [army]'s
/// reach, if it is within [days]; null if it doesn't.
double? _joiningIn(Army army, Battle battle, GameMap map, double days) {
  final road = map.road(army.roadId!);
  return _withinIn(
    gap: battle.atKm - _kmFromA(army, road),
    closing: -_kmPerDay(army, road), // the spot doesn't move
    reach: roadReachKm(troopCount(army.units)),
    limit: min(days, daysOnRoad(army, map)),
  );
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
double _kmFromA(Army army, Road road) => army.provinceId == road.provinceA
    ? army.progress * road.length
    : (1 - army.progress) * road.length;

/// [army]'s speed along [road], in km per story day toward its provinceB
/// end (negative toward provinceA); 0 if it isn't moving.
double _kmPerDay(Army army, Road road) {
  if (!army.moving) return 0;
  final speed = armySpeed(army) * road.quality;
  return army.provinceId == road.provinceA ? speed : -speed;
}

/// [x] moved on along its road for [inDays] story days, and stopped there.
Army _stopped(Army x, Road road, double inDays) {
  final km = inDays * _kmPerDay(x, road).abs();
  return x.copyWith(
    progress: min(1.0, x.progress + km / road.length),
    moving: false,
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
    nextStepAt: at.isBefore(battle.nextStepAt) ? at : battle.nextStepAt,
  );
  final stopped = _stopped(army, map.road(army.roadId!), inDays);
  return state.copyWith(
    armies: [for (final x in state.armies) x.id == army.id ? stopped : x],
    battles: [for (final b in state.battles) b.id == battle.id ? joined : b],
  );
}

/// [state] with [a] and [b] meeting [inDays] story days from now: both
/// moved on to that moment and stopped, and a battle started between them.
GameState _meet(GameState state, GameMap map, Army a, Army b, double inDays) {
  final road = map.road(a.roadId!);
  final at = _timeIn(state, inDays);
  final sa = _stopped(a, road, inDays);
  final sb = _stopped(b, road, inDays);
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
    startedAt: at,
    nextStepAt: at,
    dayEndsAt: nextMidnight(at),
  );
  return state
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
