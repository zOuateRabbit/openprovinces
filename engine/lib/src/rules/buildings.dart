import '../model/events.dart';
import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';

/// What each building costs, from the national stock. (placeholders)
const buildingCost = {
  Building.recruitmentOffice: {
    Resource.money: 5000.0,
    Resource.materials: 5000.0,
  },
  Building.barracks: {Resource.money: 15000.0, Resource.materials: 10000.0},
  Building.fortress: {Resource.money: 5000.0, Resource.materials: 20000.0},
  Building.farm: {Resource.money: 10000.0, Resource.materials: 5000.0},
  Building.market: {Resource.money: 5000.0, Resource.materials: 10000.0},
};

/// How long each building takes to build, in story time. (placeholders)
const buildingTime = {
  Building.recruitmentOffice: Duration(days: 1),
  Building.barracks: Duration(days: 2),
  Building.fortress: Duration(days: 2),
  Building.farm: Duration(days: 1),
  Building.market: Duration(days: 1),
};

/// A repair costs this share of the building's cost, and of its time.
/// (placeholder)
const repairShare = 0.5;

/// A working fortress multiplies the city bonus by this: ×1.25 becomes
/// ×1.5. (placeholder)
const fortressBonus = 1.2;

/// What building (or repairing) [building] in [provinceId] costs now: a
/// damaged one costs [repairShare] of the price.
Map<Resource, double> costOf(
  GameState state,
  String provinceId,
  Building building,
) {
  final repair = state.provinces[provinceId]!.damaged.contains(building);
  return {
    for (final MapEntry(key: r, value: amount)
        in buildingCost[building]!.entries)
      r: repair ? amount * repairShare : amount,
  };
}

/// How long building (or repairing) [building] in [provinceId] takes now.
Duration timeOf(GameState state, String provinceId, Building building) {
  final repair = state.provinces[provinceId]!.damaged.contains(building);
  final time = buildingTime[building]!;
  return repair ? time * repairShare : time;
}

/// Why [playerId] can't order [building] (or its repair) in [provinceId],
/// or null if they can: the province isn't theirs, it's built and
/// working, or it's ordered already (being built, or queued). A short
/// stock is no reason: the order waits in the queue until it can be paid.
String? buildProblem(
  GameState state,
  String playerId,
  String provinceId,
  Building building,
) {
  final province = state.provinces[provinceId];
  if (province == null) return 'No province $provinceId';
  if (province.ownerId != playerId) return 'Not your province';
  if (province.works(building)) return 'Already built';
  if (province.construction?.building == building ||
      province.queue.contains(building)) {
    return 'Already ordered';
  }
  return null;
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
/// next to start). Nothing was paid for it yet: nothing to give back.
GameState cancelQueued(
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
        queue: [...province.queue]..removeAt(index),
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
/// owner's stock can pay it now (paid then; done after [timeOf]). One that
/// can't be paid waits, and the ones after it too.
GameState startQueued(GameState state) {
  var next = state;
  for (final MapEntry(key: id, value: p) in state.provinces.entries) {
    final owner = p.ownerId;
    if (p.construction != null || p.queue.isEmpty || owner == null) continue;
    final building = p.queue.first;
    final cost = costOf(next, id, building);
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
                next.gameTime.add(timeOf(next, id, building)),
                repair: p.damaged.contains(building),
              ),
            ),
      },
    );
  }
  return next;
}

/// The whole time [c] takes, from its order to its end (a repair:
/// [repairShare] of it).
Duration constructionTime(Construction c) {
  final time = buildingTime[c.building]!;
  return c.repair ? time * repairShare : time;
}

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

/// Cutting a construction's time costs this × the building's money cost ×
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
  final money =
      buildingCost[c.building]![Resource.money]! * (c.repair ? repairShare : 1);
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
        Construction(c.building, readyAt, repair: c.repair),
      ),
    },
  );
  return finishConstructions(paid); // finished now: done at once
}

/// [state] with every construction due by now finished: the building
/// stands (repaired: no longer damaged), with an event at the time it was
/// done.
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
                  buildings: {...province.buildings, construction.building},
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
          ),
      ]);
}

/// The bonus [provinceId]'s owner gets defending its city: the city bonus,
/// × its terrain's, × [fortressBonus] with a working fortress.
double cityDefenceBonus(GameState state, GameMap map, String provinceId) =>
    cityBonus *
    terrainBonus[map.province(provinceId).terrain]! *
    (state.provinces[provinceId]!.works(Building.fortress) ? fortressBonus : 1);
