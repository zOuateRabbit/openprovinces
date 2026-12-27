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

/// [state] with the road battles that start within the next [elapsed]
/// story time: two enemy armies on the same road meet at the exact moment
/// they come within reach. Both stop there (moved on to that moment) and a
/// battle starts halfway between them, at that moment. Run before the
/// armies march: an army entering a road during [elapsed] is only seen at
/// the next run.
///
/// Armies already in a battle, or broken (morale under [breakMorale]), meet
/// no one. Armies already within reach meet at once, unless moving apart
/// (one pulled out, or turned back).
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
    // The first meeting in time; on a tie, the first pair in list order.
    ({Army a, Army b, double inDays})? first;
    for (final (i, a) in free.indexed) {
      for (final b in free.skip(i + 1)) {
        if (a.roadId != b.roadId || a.ownerId == b.ownerId) continue;
        final t = _meetingIn(a, b, map.road(a.roadId!), days);
        if (t != null && (first == null || t < first.inDays)) {
          first = (a: a, b: b, inDays: t);
        }
      }
    }
    if (first == null) return next;
    next = _meet(next, map, first.a, first.b, first.inDays);
  }
}

/// In how many story days enemies [a] and [b], on [road], come within
/// reach of each other, if it is within [days]; null if they don't. Each
/// marches at a steady speed until it reaches its road's end.
double? _meetingIn(Army a, Army b, Road road, double days) {
  final reach =
      roadReachKm(troopCount(a.units)) + roadReachKm(troopCount(b.units));
  final gap = _kmFromA(b, road) - _kmFromA(a, road);
  final closing = _kmPerDay(b, road) - _kmPerDay(a, road); // gap's change
  if (gap.abs() <= reach) {
    return gap * closing > 0 ? null : 0; // moving apart: no
  }
  if (closing == 0) return null;
  // When the gap is down to the reach, on whichever side it is.
  final t = ((gap > 0 ? reach : -reach) - gap) / closing;
  final limit = [days, _daysToEnd(a, road), _daysToEnd(b, road)].reduce(min);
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

/// Story days until [army] reaches its road's end; infinity if it isn't
/// moving.
double _daysToEnd(Army army, Road road) => army.moving
    ? (1 - army.progress) * road.length / (armySpeed(army) * road.quality)
    : double.infinity;

/// [state] with [a] and [b] meeting [inDays] story days from now: both
/// moved on to that moment and stopped, and a battle started between them.
GameState _meet(GameState state, GameMap map, Army a, Army b, double inDays) {
  final road = map.road(a.roadId!);
  final at = state.gameTime.add(
    Duration(microseconds: (inDays * Duration.microsecondsPerDay).round()),
  );
  Army stopped(Army x) {
    final km = inDays * _kmPerDay(x, road).abs();
    return x.copyWith(
      progress: min(1.0, x.progress + km / road.length),
      moving: false,
    );
  }

  final sa = stopped(a);
  final sb = stopped(b);
  final atKm = (_kmFromA(sa, road) + _kmFromA(sb, road)) / 2;
  final battle = Battle(
    id: 'road:${a.id}:${b.id}',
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
      )
      .withEvents([
        BattleStarted(at, battle.provinceId, [a.ownerId, b.ownerId]),
      ]);
}
