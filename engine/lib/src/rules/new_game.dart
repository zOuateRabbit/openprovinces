import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_settings.dart';
import '../model/match_state.dart';

/// A new match on [map]. Each player owns their capital, plus the provinces
/// [extraOwners] gives them (province id -> player id), and has one army of
/// [startingInfantry] there. Every other province is neutral.
GameState newGame({
  required GameMap map,
  required List<Player> players,
  required DateTime start, // story date: later set by the era
  Map<String, String> extraOwners = const {},
  MatchSettings settings = const MatchSettings(),
  int startingInfantry = 10,
  int randomSeed = 0,
}) {
  final owners = {
    ...extraOwners,
    for (final p in players) p.capitalId: p.id, // a capital always wins
  };
  for (final id in owners.keys) {
    if (!map.hasProvince(id)) {
      throw ArgumentError('No province $id on map ${map.id}');
    }
  }
  return GameState(
    mapId: map.id,
    settings: settings,
    gameTime: start,
    randomSeed: randomSeed,
    players: players,
    provinces: {
      for (final p in map.provinces) p.id: ProvinceState(ownerId: owners[p.id]),
    },
    armies: [
      for (final (i, p) in players.indexed)
        Army(
          id: 'army-${i + 1}',
          ownerId: p.id,
          units: {'infantry': startingInfantry},
          provinceId: p.capitalId,
        ),
    ],
  );
}
