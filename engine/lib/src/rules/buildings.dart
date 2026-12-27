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

/// Why [playerId] can't build (or repair) [building] in [provinceId] now,
/// or null if they can: the province isn't theirs, the city is already
/// building something, it's built and working, or the stock is short.
String? buildProblem(
  GameState state,
  String playerId,
  String provinceId,
  Building building,
) {
  final province = state.provinces[provinceId];
  if (province == null) return 'No province $provinceId';
  if (province.ownerId != playerId) return 'Not your province';
  if (province.construction != null) return 'Already building';
  if (province.works(building)) return 'Already built';
  for (final MapEntry(key: r, value: amount) in costOf(
    state,
    provinceId,
    building,
  ).entries) {
    if (state.stockOf(playerId, r) < amount) return 'Not enough ${r.name}';
  }
  return null;
}

/// [state] with [playerId] building [building] in [provinceId] (repairing
/// it, if it is damaged): paid now from the stock, done after [timeOf].
/// Throws a StateError saying why (see [buildProblem]) if it can't.
GameState orderBuild(
  GameState state,
  String playerId,
  String provinceId,
  Building building,
) {
  final problem = buildProblem(state, playerId, provinceId, building);
  if (problem != null) throw StateError(problem);
  final province = state.provinces[provinceId]!;
  final cost = costOf(state, provinceId, building);
  return state.copyWith(
    stocks: {
      ...state.stocks,
      playerId: {
        for (final r in Resource.values)
          r: state.stockOf(playerId, r) - (cost[r] ?? 0),
      },
    },
    provinces: {
      ...state.provinces,
      provinceId: province.withConstruction(
        Construction(
          building,
          state.gameTime.add(timeOf(state, provinceId, building)),
          repair: province.damaged.contains(building),
        ),
      ),
    },
  );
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
