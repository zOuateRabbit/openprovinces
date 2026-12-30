import 'package:engine/engine.dart';

import '../map/map_loader.dart';
import 'backend.dart';
import 'local_games.dart';
import 'save_files.dart' show SaveStore;

/// A game ready to be shown by the MapScreen: its [map], where it is
/// ([game]), and who runs it. (Online, the game's id is the match's.)
typedef OpenGame = ({GameMap map, SavedGame game, GameBackend backend});

/// [game], to go on with on this device, kept in [games].
Future<OpenGame> openLocalGame(SavedGame game, LocalGames games) async => (
  map: await loadMap(game.mapAsset),
  game: game,
  backend: LocalBackend(canSave: games is SaveStore),
);

/// A new test game against the bot, on the test map (until maps and
/// scenarios can be chosen), to keep in [games].
Future<OpenGame> newTestGame(LocalGames games) async {
  const asset = 'test_map';
  final map = await loadMap(asset);
  final state = newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E', isBot: true),
    ],
    start: DateTime.utc(1914, 6, 1), // placeholder until eras
    extraOwners: {'B': 'p1', 'D': 'p2'},
    cityGarrison: 1000, // to try: every other city defends
    startingGuns: 50,
  );
  return (
    map: map,
    game: (
      gameId: newGameId(DateTime.now()),
      state: state,
      playerId: 'p1', // you play Westmark
      mapAsset: asset,
    ),
    backend: LocalBackend(canSave: games is SaveStore),
  );
}
