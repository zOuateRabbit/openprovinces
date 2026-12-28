import 'dart:math' as math;

import '../model/events.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'buildings.dart';

/// What one gun costs, from the national stock. (placeholders)
const gunCost = {Resource.money: 2000.0, Resource.materials: 3000.0};

/// How long a level 1 factory takes to make one gun. (placeholder)
const gunTime = Duration(hours: 12);

/// A factory's level 2 makes guns this many times as fast as level 1; each
/// level after adds [levelYield] of the gain before: ×1, ×1.5, ×1.75 for
/// levels 1 to 3. (placeholder)
const factoryFactor = 1.5;

/// How many times as fast as a level 1 factory one at [level] makes guns:
/// 1, 1.5, 1.75.
double factorySpeed(int level) =>
    1 +
    (factoryFactor - 1) *
        (1 - math.pow(levelYield, level - 1)) /
        (1 - levelYield);

/// The share of a city's guns its new owner takes when it changes hands
/// (captured, or rebelled); the rest are lost. (placeholder)
const capturedGunShare = 0.5;

/// The guns [province]'s new owner takes: [capturedGunShare] of them,
/// rounded down.
int capturedGuns(ProvinceState province) =>
    (province.guns * capturedGunShare).floor();

/// What [guns] guns cost.
Map<Resource, double> gunsCost(int guns) => {
  for (final MapEntry(key: r, value: amount) in gunCost.entries)
    r: amount * guns,
};

/// How long [provinceId]'s factory takes to make [guns] guns, at its level
/// now: [gunTime] each, ÷ its [factorySpeed].
Duration gunsTime(GameState state, String provinceId, int guns) {
  final level = state.provinces[provinceId]!.levelOf(Building.factory);
  return gunTime * (guns / factorySpeed(level < 1 ? 1 : level));
}

/// Why [playerId] can't order [guns] guns in [provinceId], or null if they
/// can: the province isn't theirs, it has no working factory, or [guns] is
/// below 1. A short stock is no reason: the order waits in the gun queue.
String? gunProblem(
  GameState state,
  String playerId,
  String provinceId,
  int guns,
) {
  final province = state.provinces[provinceId];
  if (province == null) return 'No province $provinceId';
  if (province.ownerId != playerId) return 'Not your province';
  if (!province.works(Building.factory)) return 'No working factory';
  if (guns < 1) return 'At least 1 gun';
  return null;
}

/// [state] with [playerId]'s order of [guns] guns at the end of
/// [provinceId]'s gun queue; started at once if the factory is free and the
/// stock can pay (see [startGuns]). Throws a StateError saying why (see
/// [gunProblem]) if it can't be ordered.
GameState orderGuns(
  GameState state,
  String playerId,
  String provinceId,
  int guns,
) {
  final problem = gunProblem(state, playerId, provinceId, guns);
  if (problem != null) throw StateError(problem);
  final province = state.provinces[provinceId]!;
  return startGuns(
    state.copyWith(
      provinces: {
        ...state.provinces,
        provinceId: province.copyWith(gunQueue: [...province.gunQueue, guns]),
      },
    ),
  );
}

/// [state] without the [index]th order of [provinceId]'s gun queue (0: the
/// next to start). Nothing was paid for it yet: nothing to give back.
GameState cancelGuns(
  GameState state,
  String playerId,
  String provinceId,
  int index,
) {
  final province = state.provinces[provinceId]!;
  if (province.ownerId != playerId) throw StateError('Not your province');
  return state.copyWith(
    provinces: {
      ...state.provinces,
      provinceId: province.copyWith(
        gunQueue: [...province.gunQueue]..removeAt(index),
      ),
    },
  );
}

/// [state] with each free working factory starting its next gun order, if
/// its owner's stock can pay it now (paid then; done after [gunsTime]). One
/// that can't be paid waits, and the ones after it too.
GameState startGuns(GameState state) {
  var next = state;
  for (final MapEntry(key: id, value: p) in state.provinces.entries) {
    final owner = p.ownerId;
    if (owner == null || p.gunBatch != null || p.gunQueue.isEmpty) continue;
    if (!p.works(Building.factory)) continue;
    final guns = p.gunQueue.first;
    final cost = gunsCost(guns);
    if (!canPay(next, owner, cost)) continue;
    next = next.copyWith(
      stocks: {
        ...next.stocks,
        owner: {
          for (final r in Resource.values)
            r: next.stockOf(owner, r) - (cost[r] ?? 0),
        },
      },
      provinces: {
        ...next.provinces,
        id: p
            .copyWith(gunQueue: p.gunQueue.sublist(1))
            .withGunBatch(
              GunBatch(
                guns,
                next.gameTime,
                next.gameTime.add(gunsTime(next, id, guns)),
              ),
            ),
      },
    );
  }
  return next;
}

/// How far [provinceId]'s batch of guns is, from 0 to 1; null if it is
/// making none.
double? gunProgress(GameState state, String provinceId) {
  final b = state.provinces[provinceId]?.gunBatch;
  if (b == null) return null;
  final total = b.readyAt.difference(b.startedAt).inMicroseconds;
  if (total <= 0) return 1;
  final done = state.gameTime.difference(b.startedAt).inMicroseconds;
  return (done / total).clamp(0.0, 1.0);
}

/// [state] with every batch of guns due by now finished: its guns join the
/// city's, with an event at the time it was done; then the next orders
/// start (see [startGuns]).
GameState finishGuns(GameState state) {
  final done = [
    for (final MapEntry(key: id, value: p) in state.provinces.entries)
      if (p.gunBatch case final b? when !b.readyAt.isAfter(state.gameTime))
        (id: id, province: p, batch: b),
  ];
  if (done.isEmpty) return startGuns(state);
  return startGuns(
    state
        .copyWith(
          provinces: {
            ...state.provinces,
            for (final (:id, :province, :batch) in done)
              id: province
                  .copyWith(guns: province.guns + batch.guns)
                  .withGunBatch(null),
          },
        )
        .withEvents([
          for (final (:id, :province, :batch) in done)
            GunsMade(batch.readyAt, id, province.ownerId!, batch.guns),
        ]),
  );
}

/// What a gun is worth in a battle's strength, in men: an army's (or a
/// garrison's) strength is (men + guns × this) × morale. (placeholder)
const gunWorth = 100;

/// How fast guns march, in km per story day on a normal road: an army with
/// guns marches at this pace (slower than infantry). (placeholder)
const gunSpeedKmPerDay = 15.0;

/// [guns] (with [wear], the fraction of a gun lost before) after a troop
/// of [men] men loses [lost] of them: it loses the same share of its guns,
/// the fractions adding up in the wear until they make a whole gun. A troop
/// with no men left has no guns left.
({int guns, double wear}) gunsAfterLosses(
  int guns,
  double wear,
  int men,
  int lost,
) {
  if (guns == 0) return (guns: 0, wear: 0);
  if (lost >= men) return (guns: 0, wear: 0);
  final exact = guns * lost / men + wear;
  final whole = exact.floor();
  return (guns: guns - whole, wear: exact - whole);
}

/// [state] with [guns] of the city's guns taken into army [armyId], which
/// stands in one of [playerId]'s cities, not fighting.
GameState takeGuns(GameState state, String playerId, String armyId, int guns) {
  final (army, province) = _armyInOwnCity(state, playerId, armyId);
  _checkGuns(guns, province.guns, 'the city');
  return _moveGuns(state, army, province, guns);
}

/// [state] with [guns] of army [armyId]'s guns left in the city it stands
/// in, one of [playerId]'s.
GameState leaveGuns(GameState state, String playerId, String armyId, int guns) {
  final (army, province) = _armyInOwnCity(state, playerId, armyId);
  _checkGuns(guns, army.guns, 'the army');
  return _moveGuns(state, army, province, -guns);
}

/// [state] with [guns] guns moved from [province]'s city into [army] (out
/// of it if negative).
GameState _moveGuns(
  GameState state,
  Army army,
  ProvinceState province,
  int guns,
) => state.copyWith(
  armies: [
    for (final a in state.armies)
      a.id == army.id ? a.copyWith(guns: a.guns + guns) : a,
  ],
  provinces: {
    ...state.provinces,
    army.provinceId: province.copyWith(guns: province.guns - guns),
  },
);

/// Army [armyId] of [playerId], standing in one of [playerId]'s cities, and
/// that city's province state.
(Army, ProvinceState) _armyInOwnCity(
  GameState state,
  String playerId,
  String armyId,
) {
  final army = state.armies.firstWhere(
    (a) => a.id == armyId,
    orElse: () => throw ArgumentError('No army $armyId'),
  );
  if (army.ownerId != playerId) {
    throw StateError('Army $armyId does not belong to $playerId');
  }
  final province = state.provinces[army.provinceId]!;
  if (army.roadId != null || province.ownerId != playerId) {
    throw StateError('Army $armyId is not in one of your cities');
  }
  return (army, province);
}

/// Throws unless 0 < [guns] <= [available].
void _checkGuns(int guns, int available, String from) {
  if (guns <= 0 || guns > available) {
    throw StateError('Cannot move $guns guns: $from has $available');
  }
}
