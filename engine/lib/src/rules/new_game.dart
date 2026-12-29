import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_settings.dart';
import '../model/match_state.dart';
import 'economy.dart';
import 'history.dart';

/// A new match on [map]. Each player owns their capital, plus the provinces
/// [extraOwners] gives them (province id -> player id). Each capital has a
/// garrison of [startingGarrison] men and one army of [startingInfantry]
/// men with [startingGuns] guns. Every other province is neutral, at
/// [neutralMorale] (a militia); every province but the capitals starts
/// with a garrison of [cityGarrison] men (none by default). Each nation's
/// stock starts with [startingStockDays] of its production.
GameState newGame({
  required GameMap map,
  required List<Player> players,
  required DateTime start, // story date: later set by the era
  Map<String, String> extraOwners = const {},
  MatchSettings settings = const MatchSettings(),
  int startingInfantry = 10000,
  int startingGarrison = 10000,
  int startingGuns = 0,
  int cityGarrison = 0,
  int randomSeed = 0,
}) {
  final capitals = {for (final p in players) p.capitalId};
  final owners = {
    ...extraOwners,
    for (final p in players) p.capitalId: p.id, // a capital always wins
  };
  for (final id in owners.keys) {
    if (!map.hasProvince(id)) {
      throw ArgumentError('No province $id on map ${map.id}');
    }
  }
  final state = GameState(
    mapId: map.id,
    settings: settings,
    gameTime: start,
    randomSeed: randomSeed,
    players: players,
    provinces: {
      for (final p in map.provinces)
        p.id: ProvinceState(
          ownerId: owners[p.id],
          homeOwnerId: owners[p.id],
          morale: owners[p.id] == null ? neutralMorale : 100,
          garrison: capitals.contains(p.id)
              ? {'infantry': startingGarrison}
              : cityGarrison > 0
              ? {'infantry': cityGarrison}
              : const {},
          // Capitals start with a recruitment office.
          buildings: capitals.contains(p.id)
              ? const {Building.recruitmentOffice}
              : const {},
        ),
    },
    nextArmyNumber: players.length + 1,
    armies: [
      for (final (i, p) in players.indexed)
        Army(
          id: 'army-${i + 1}',
          name: '1st Army',
          ownerId: p.id,
          units: {'infantry': startingInfantry},
          provinceId: p.capitalId,
          targetMen: startingInfantry,
          guns: startingGuns,
          targetGuns: startingGuns,
        ),
    ],
  );
  // The first snapshot: the match as it starts.
  final stocked = state.copyWith(
    stocks: {
      for (final p in players)
        p.id: {
          for (final MapEntry(key: r, value: perDay)
              in nationalProductionPerDay(state, map, p.id).entries)
            r: perDay * startingStockDays,
        },
    },
  );
  return takeSnapshot(stocked, start);
}

/// The morale of a neutral province's garrison: a militia, weaker than a
/// regular army. (placeholder)
const neutralMorale = 50.0;

/// How many days of its production a nation's stock starts with.
/// (placeholder)
const startingStockDays = 3;
