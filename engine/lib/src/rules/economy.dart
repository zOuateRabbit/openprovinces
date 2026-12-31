import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'buildings.dart';
import 'rail_links.dart';
import 'recruitment.dart';

/// What each terrain produces per story day, per man of the province's base
/// recruitment. A plains province with a base of 500 men gives 6,000 food,
/// 2,000 materials and 3,000 money a day, before [provinceFactor].
/// (placeholders)
const terrainMix = {
  Terrain.plains: {
    Resource.food: 12.0,
    Resource.materials: 4.0,
    Resource.money: 6.0,
  },
  Terrain.hills: {
    Resource.food: 6.0,
    Resource.materials: 10.0,
    Resource.money: 6.0,
  },
  Terrain.mountains: {
    Resource.food: 3.0,
    Resource.materials: 14.0,
    Resource.money: 4.0,
  },
  Terrain.forest: {
    Resource.food: 6.0,
    Resource.materials: 12.0,
    Resource.money: 4.0,
  },
  Terrain.urban: {
    Resource.food: 3.0,
    Resource.materials: 4.0,
    Resource.money: 14.0,
  },
};

/// What a working farm (food) or market (money) multiplies its province's
/// production by, at level 1 (see buildingFactor). (placeholder)
const farmFactor = 1.5;
const marketFactor = 1.5;

/// What a working mine, and a working sawmill, multiply their province's
/// materials by at level 1, on each terrain. (placeholders)
const mineFactor = {
  Terrain.plains: 1.2,
  Terrain.hills: 1.6,
  Terrain.mountains: 1.75,
  Terrain.forest: 1.2,
  Terrain.urban: 1.1,
};
const sawmillFactor = {
  Terrain.plains: 1.3,
  Terrain.hills: 1.3,
  Terrain.mountains: 1.2,
  Terrain.forest: 1.75,
  Terrain.urban: 1.1,
};

/// Of the mine and the sawmill, the one that gives more on [terrain] (the
/// sawmill if they give the same).
Building bestForMaterials(Terrain terrain) =>
    mineFactor[terrain]! > sawmillFactor[terrain]!
    ? Building.mine
    : Building.sawmill;

/// What [provinceId] produces per story day for its owner: its terrain's
/// mix × its base × [provinceFactor] (the same as recruitment), × a farm's
/// or market's bonus, or for materials its mine's and sawmill's added up,
/// × its bonus for being linked by rail to the capital. Nothing if neutral.
/// [linkFactors]: its owner's [railLinkFactors], if known already.
Map<Resource, double> productionPerDay(
  GameState state,
  GameMap map,
  String provinceId, {
  Map<String, double>? linkFactors,
}) {
  final province = map.province(provinceId);
  final built = state.provinces[provinceId]!;
  final owner = built.ownerId;
  final links =
      linkFactors ??
      (owner == null
          ? const <String, double>{}
          : railLinkFactors(state, map, owner));
  final factor =
      province.baseRecruitment *
      provinceFactor(state, provinceId) *
      (links[provinceId] ?? 1);
  double bonus(Resource r) => switch (r) {
    Resource.food => buildingFactor(built, Building.farm, farmFactor),
    Resource.money => buildingFactor(built, Building.market, marketFactor),
    Resource.materials =>
      buildingFactor(built, Building.mine, mineFactor[province.terrain]!) +
          buildingFactor(
            built,
            Building.sawmill,
            sawmillFactor[province.terrain]!,
          ) -
          1,
  };
  return {
    for (final MapEntry(key: resource, value: perMan)
        in terrainMix[province.terrain]!.entries)
      resource: perMan * factor * bonus(resource),
  };
}

/// What [playerId] produces per story day, all provinces together.
Map<Resource, double> nationalProductionPerDay(
  GameState state,
  GameMap map,
  String playerId,
) {
  final total = {for (final r in Resource.values) r: 0.0};
  final linkFactors = railLinkFactors(state, map, playerId);
  for (final MapEntry(key: id, value: p) in state.provinces.entries) {
    if (p.ownerId != playerId) continue;
    for (final MapEntry(key: r, value: amount) in productionPerDay(
      state,
      map,
      id,
      linkFactors: linkFactors,
    ).entries) {
      total[r] = total[r]! + amount;
    }
  }
  return total;
}

/// [state] after [elapsed] story time of production: every player's stock
/// grows by what their provinces produce.
GameState produce(GameState state, GameMap map, Duration elapsed) {
  final days = elapsed.inMicroseconds / Duration.microsecondsPerDay;
  if (days == 0) return state;
  return state.copyWith(
    stocks: {
      ...state.stocks,
      for (final p in state.players)
        p.id: {
          for (final MapEntry(key: r, value: perDay)
              in nationalProductionPerDay(state, map, p.id).entries)
            r: state.stockOf(p.id, r) + perDay * days,
        },
    },
  );
}
