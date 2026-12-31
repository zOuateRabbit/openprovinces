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

/// The map of a new game (until maps and scenarios can be chosen).
const newGameMap = 'test_map';

/// The nations of a new game, by player id: their name and capital.
const newGameNations = {
  'p1': (name: 'Westmark', capitalId: 'A'),
  'p2': (name: 'Eastholm', capitalId: 'E'),
};

/// What the player chooses for a new game (see NewGameScreen).
class NewGameSetup {
  const NewGameSetup({
    this.playerId = 'p1',
    this.speed = defaultSpeed,
    this.gauge,
    this.victory = const VictoryRules(),
  });

  /// Their nation, of [newGameNations]; a bot plays the other one.
  final String playerId;

  /// The speed the game opens at; it can be changed while playing.
  final int speed;

  /// The gauge of their railways, the bot having the other one; null: the
  /// standard one for everyone.
  final RailGauge? gauge;

  final VictoryRules victory;

  RailGauge gaugeOf(String id) => switch (gauge) {
    null => RailGauge.standard,
    final own when id == playerId => own,
    final own => RailGauge.values.firstWhere((g) => g != own),
  };
}

/// A new game against the bot, as [setup] says, to keep in [games].
Future<OpenGame> newTestGame(
  LocalGames games, [
  NewGameSetup setup = const NewGameSetup(),
]) async {
  const asset = newGameMap;
  final map = await loadMap(asset);
  final state = newGame(
    map: map,
    players: [
      for (final MapEntry(key: id, value: nation) in newGameNations.entries)
        Player(
          id: id,
          name: nation.name,
          capitalId: nation.capitalId,
          isBot: id != setup.playerId,
          gauge: setup.gaugeOf(id),
        ),
    ],
    settings: MatchSettings(
      speed: setup.speed.toDouble(),
      victory: setup.victory,
    ),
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
      playerId: setup.playerId,
      mapAsset: asset,
    ),
    backend: LocalBackend(canSave: games is SaveStore),
  );
}
