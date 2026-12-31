import 'dart:math' as math;

import '../model/events.dart';
import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';

/// What each building's level 1 costs, from the national stock; each level
/// after costs [levelGrowth] times the one before. (placeholders)
const buildingCost = {
  Building.recruitmentOffice: {
    Resource.money: 5000.0,
    Resource.materials: 5000.0,
  },
  Building.barracks: {Resource.money: 15000.0, Resource.materials: 10000.0},
  Building.fortress: {Resource.money: 5000.0, Resource.materials: 20000.0},
  Building.farm: {Resource.money: 10000.0, Resource.materials: 5000.0},
  Building.market: {Resource.money: 5000.0, Resource.materials: 10000.0},
  Building.mine: {Resource.money: 10000.0, Resource.materials: 5000.0},
  Building.sawmill: {Resource.money: 10000.0, Resource.materials: 5000.0},
  Building.factory: {Resource.money: 20000.0, Resource.materials: 20000.0},
  Building.railwayStation: {
    Resource.money: 10000.0,
    Resource.materials: 10000.0,
  },
};

/// How long each building's level 1 takes to build, in story time; each
/// level after takes [levelGrowth] times the one before. (placeholders)
const buildingTime = {
  Building.recruitmentOffice: Duration(days: 1),
  Building.barracks: Duration(days: 2),
  Building.fortress: Duration(days: 2),
  Building.farm: Duration(days: 1),
  Building.market: Duration(days: 1),
  Building.mine: Duration(days: 1),
  Building.sawmill: Duration(days: 1),
  Building.factory: Duration(days: 2),
  Building.railwayStation: Duration(days: 1),
};

/// The highest level of each building. (placeholders)
const maxLevel = {
  Building.recruitmentOffice: 1, // an on/off switch for recruiting
  Building.barracks: 3,
  Building.fortress: 3,
  Building.farm: 3,
  Building.market: 3,
  Building.mine: 3,
  Building.sawmill: 3,
  Building.factory: 3,
  Building.railwayStation: 1,
};

/// Each level costs, and takes, this many times the level before: a farm's
/// level 2 costs 20k / 10k and takes 2 days. (placeholder)
const levelGrowth = 2.0;

/// Each level adds this share of the bonus the level before added: a
/// farm's +50 % food, then +25 %, then +12.5 %. (placeholder)
const levelYield = 0.5;

/// A repair costs this share of the building's cost, and of its time, at
/// every level it has. (placeholder)
const repairShare = 0.5;

/// A working fortress (level 1) multiplies the city bonus by this: ×1.25
/// becomes ×1.5. (placeholder)
const fortressBonus = 1.2;

/// What [building]'s level [level] costs to build (or, with [repair], what
/// repairing a damaged one at [level] costs: [repairShare] of all its
/// levels' prices).
Map<Resource, double> levelCost(
  Building building,
  int level, {
  bool repair = false,
}) {
  final times = _times(level, repair: repair);
  return {
    for (final MapEntry(key: r, value: amount)
        in buildingCost[building]!.entries)
      r: amount * times,
  };
}

/// How long [building]'s level [level] takes to build (or, with [repair],
/// to repair at that level: [repairShare] of all its levels' times).
Duration levelTime(Building building, int level, {bool repair = false}) {
  final times = _times(level, repair: repair);
  return buildingTime[building]! * times;
}

/// How many times level 1's price (and time) [level] costs: 1, 2, 4... A
/// repair at [level]: [repairShare] of all its levels' together.
double _times(int level, {required bool repair}) {
  double grown(int l) => math.pow(levelGrowth, l - 1).toDouble();
  if (!repair) return grown(level);
  var all = 0.0;
  for (var l = 1; l <= level; l++) {
    all += grown(l);
  }
  return repairShare * all;
}

/// What one order of a building does: builds its [level], or repairs it at
/// that level.
typedef BuildStep = ({int level, bool repair});

/// What a new order of [building] in [province] would do, after those
/// already going on or waiting: the repair of a damaged one first, then
/// level after level.
BuildStep nextStep(ProvinceState province, Building building) =>
    _stepAfter(province, building, province.queue);

/// What the [index]th order of [province]'s queue will do.
BuildStep queuedStep(ProvinceState province, int index) =>
    _stepAfter(province, province.queue[index], province.queue.take(index));

/// What an order of [building] does once the construction going on and the
/// orders [before] it are done.
BuildStep _stepAfter(
  ProvinceState province,
  Building building,
  Iterable<Building> before,
) {
  final ahead =
      before.where((b) => b == building).length +
      (province.construction?.building == building ? 1 : 0);
  final level = province.levelOf(building) + ahead;
  if (!province.damaged.contains(building)) {
    return (level: level + 1, repair: false);
  }
  return (level: level, repair: ahead == 0); // the first one repairs
}

/// The level [province]'s next order of [building] builds, or repairs (see
/// [nextStep]).
int nextLevel(ProvinceState province, Building building) =>
    nextStep(province, building).level;

/// What a new order of [building] in [provinceId] costs (see [nextStep]):
/// its next level, or the repair of a damaged one.
Map<Resource, double> costOf(
  GameState state,
  String provinceId,
  Building building,
) {
  final step = nextStep(state.provinces[provinceId]!, building);
  return levelCost(building, step.level, repair: step.repair);
}

/// How long a new order of [building] in [provinceId] takes, once started.
Duration timeOf(GameState state, String provinceId, Building building) {
  final step = nextStep(state.provinces[provinceId]!, building);
  return levelTime(building, step.level, repair: step.repair);
}

/// What [province]'s [building] multiplies its effect by, from a level 1
/// [factor] (a farm: 1.5): each level adds [levelYield] of the bonus the
/// level before added (1.5, 1.75, 1.875). 1 if it isn't working.
double buildingFactor(
  ProvinceState province,
  Building building,
  double factor,
) {
  if (!province.works(building)) return 1;
  final level = province.levelOf(building);
  final first = factor - 1;
  return 1 + first * (1 - math.pow(levelYield, level)) / (1 - levelYield);
}

/// Why [playerId] can't order [building]'s next level (or its repair) in
/// [provinceId], or null if they can: the province isn't theirs, it's
/// working at its [maxLevel], or all its levels are ordered already (being
/// built, or queued). A short stock is no reason: the order waits in the
/// queue until it can be paid.
String? buildProblem(
  GameState state,
  String playerId,
  String provinceId,
  Building building,
) {
  final province = state.provinces[provinceId];
  if (province == null) return 'No province $provinceId';
  if (province.ownerId != playerId) return 'Not your province';
  if (nextLevel(province, building) <= maxLevel[building]!) return null;
  if (province.construction?.building == building ||
      province.queue.contains(building)) {
    return 'Already ordered';
  }
  // Standing (working or not: its upkeep may be unpaid).
  return maxLevel[building] == 1 ? 'Already built' : 'At its top level';
}

/// Whether [playerId]'s stock holds all of [cost].
bool canPay(GameState state, String playerId, Map<Resource, double> cost) =>
    cost.entries.every((e) => state.stockOf(playerId, e.key) >= e.value);

/// [state] with [playerId]'s order of [building] (or its repair) at the
/// end of [provinceId]'s queue; started at once if the city is free and
/// the stock can pay (see [startQueued]). Throws a StateError saying why
/// (see [buildProblem]) if it can't be ordered.
GameState orderBuild(
  GameState state,
  String playerId,
  String provinceId,
  Building building,
) {
  final problem = buildProblem(state, playerId, provinceId, building);
  if (problem != null) throw StateError(problem);
  final province = state.provinces[provinceId]!;
  return startQueued(
    state.copyWith(
      provinces: {
        ...state.provinces,
        provinceId: province.copyWith(queue: [...province.queue, building]),
      },
    ),
  );
}

/// [state] without the [index]th building of [provinceId]'s queue (0: the
/// next to start), nor the orders of the same building after it: its higher
/// levels can't be built without it. Nothing was paid for them yet: nothing
/// to give back.
GameState cancelQueued(
  GameState state,
  String playerId,
  String provinceId,
  int index,
) {
  final province = state.provinces[provinceId]!;
  if (province.ownerId != playerId) throw StateError('Not your province');
  final cancelled = province.queue[index];
  return state.copyWith(
    provinces: {
      ...state.provinces,
      provinceId: province.copyWith(
        queue: [
          for (final (i, b) in province.queue.indexed)
            if (i < index || b != cancelled) b,
        ],
      ),
    },
  );
}

/// Whether [provinceId]'s next queued building waits for money: the city
/// is free, but the stock can't pay it yet.
bool waitsForMoney(GameState state, String provinceId) {
  final p = state.provinces[provinceId]!;
  return p.construction == null && p.queue.isNotEmpty;
}

/// [state] with each free city starting its next queued building, if its
/// owner's stock can pay it now (paid then; done after [levelTime]). One that
/// can't be paid waits, and the ones after it too.
GameState startQueued(GameState state) {
  var next = state;
  for (final MapEntry(key: id, value: p) in state.provinces.entries) {
    final owner = p.ownerId;
    if (p.construction != null || p.queue.isEmpty || owner == null) continue;
    final building = p.queue.first;
    final (:level, :repair) = queuedStep(p, 0);
    final cost = levelCost(building, level, repair: repair);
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
            .copyWith(queue: p.queue.sublist(1))
            .withConstruction(
              Construction(
                building,
                next.gameTime.add(levelTime(building, level, repair: repair)),
                repair: repair,
                level: level,
              ),
            ),
      },
    );
  }
  return next;
}

/// The whole time [c] takes, from its order to its end.
Duration constructionTime(Construction c) =>
    levelTime(c.building, c.level, repair: c.repair);

/// How far [provinceId]'s construction is, from 0 (just ordered) to 1
/// (done); null if it is building nothing.
double? constructionProgress(GameState state, String provinceId) {
  final c = state.provinces[provinceId]?.construction;
  if (c == null) return null;
  final left = c.readyAt.difference(state.gameTime);
  final total = constructionTime(c);
  return (1 - left.inMicroseconds / total.inMicroseconds).clamp(0.0, 1.0);
}

/// Paying to build faster: halve the time left, or finish at once.
enum Rush { speedUp, finish }

/// Cutting a construction's time costs this × its money cost ×
/// the share of its whole time cut: finishing a half-done barracks (15k
/// money) costs 2 × 15k × 0.5 = 15k. (placeholder)
const rushPrice = 2.0;

/// What [rush] costs now for [provinceId]'s construction, in money; 0 if
/// it is building nothing.
double rushCost(GameState state, String provinceId, Rush rush) {
  final c = state.provinces[provinceId]?.construction;
  if (c == null) return 0;
  final share = 1 - constructionProgress(state, provinceId)!; // time left
  final cut = rush == Rush.finish ? share : share / 2;
  final money = levelCost(
    c.building,
    c.level,
    repair: c.repair,
  )[Resource.money]!;
  return rushPrice * money * cut;
}

/// Why [playerId] can't [rush] [provinceId]'s construction now, or null if
/// they can: the province isn't theirs, it is building nothing, or the
/// money is short.
String? rushProblem(
  GameState state,
  String playerId,
  String provinceId,
  Rush rush,
) {
  final province = state.provinces[provinceId];
  if (province == null) return 'No province $provinceId';
  if (province.ownerId != playerId) return 'Not your province';
  if (province.construction == null) return 'Not building';
  if (state.stockOf(playerId, Resource.money) <
      rushCost(state, provinceId, rush)) {
    return 'Not enough money';
  }
  return null;
}

/// [state] with [playerId] paying [rushCost] to [rush] [provinceId]'s
/// construction: half its time left, or finished now (with its event).
/// Throws a StateError saying why (see [rushProblem]) if it can't.
GameState orderRush(
  GameState state,
  String playerId,
  String provinceId,
  Rush rush,
) {
  final problem = rushProblem(state, playerId, provinceId, rush);
  if (problem != null) throw StateError(problem);
  final province = state.provinces[provinceId]!;
  final c = province.construction!;
  final left = c.readyAt.difference(state.gameTime);
  final readyAt = state.gameTime.add(
    rush == Rush.finish ? Duration.zero : left ~/ 2,
  );
  final paid = state.copyWith(
    stocks: {
      ...state.stocks,
      playerId: {
        for (final r in Resource.values)
          r:
              state.stockOf(playerId, r) -
              (r == Resource.money ? rushCost(state, provinceId, rush) : 0),
      },
    },
    provinces: {
      ...state.provinces,
      provinceId: province.withConstruction(
        Construction(c.building, readyAt, repair: c.repair, level: c.level),
      ),
    },
  );
  return finishConstructions(paid); // finished now: done at once
}

/// [state] with every construction due by now finished: the building
/// stands at its new level (repaired: no longer damaged), with an event at
/// the time it was done.
GameState finishConstructions(GameState state) {
  final done = [
    for (final MapEntry(key: id, value: p) in state.provinces.entries)
      if (p.construction case final c? when !c.readyAt.isAfter(state.gameTime))
        (id: id, province: p, construction: c),
  ];
  if (done.isEmpty) return state;
  return state
      .copyWith(
        provinces: {
          ...state.provinces,
          for (final (:id, :province, :construction) in done)
            id: province
                .copyWith(
                  levels: {
                    ...province.levels,
                    construction.building: construction.level,
                  },
                  damaged: {...province.damaged}..remove(construction.building),
                )
                .withConstruction(null),
        },
      )
      .withEvents([
        for (final (:id, :province, :construction) in done)
          BuildingFinished(
            construction.readyAt,
            id,
            province.ownerId!,
            construction.building,
            repaired: construction.repair,
            level: construction.level,
          ),
      ]);
}

/// The bonus [provinceId]'s owner gets defending its city: the city bonus,
/// × its terrain's, × a working fortress's ([fortressBonus] at level 1,
/// see [buildingFactor]).
double cityDefenceBonus(GameState state, GameMap map, String provinceId) =>
    cityBonus *
    terrainBonus[map.province(provinceId).terrain]! *
    buildingFactor(
      state.provinces[provinceId]!,
      Building.fortress,
      fortressBonus,
    );
