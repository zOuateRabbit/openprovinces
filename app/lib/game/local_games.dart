import 'package:engine/engine.dart';

/// A game played at this screen, as it is kept: the engine's state (see
/// gameStateToJson), who plays, the map's asset, and [gameId], which stays
/// the same all along a game (each has its own autosave).
typedef SavedGame = ({
  String gameId,
  GameState state,
  String playerId,
  String mapAsset,
});

/// A game to go on with, where it was left.
typedef LocalGame = ({SavedGame game, DateTime savedAt});

/// The games played on this device, each where it was left.
abstract class LocalGames {
  /// Them all, the last played first.
  Future<List<LocalGame>> games();

  /// Keeps [game] as it is now, in place of how it was before.
  Future<void> keep(SavedGame game);

  /// Forgets the game [gameId] (not the saves made of it by hand).
  Future<void> delete(String gameId);
}

/// Games kept until the app closes: in a browser, which has no files.
class MemoryGames implements LocalGames {
  final _games = <String, LocalGame>{};

  @override
  Future<List<LocalGame>> games() async => lastPlayedFirst(_games.values);

  @override
  Future<void> keep(SavedGame game) async =>
      _games[game.gameId] = (game: game, savedAt: DateTime.now());

  @override
  Future<void> delete(String gameId) async => _games.remove(gameId);
}

/// [games] in the order the home screen shows them.
List<LocalGame> lastPlayedFirst(Iterable<LocalGame> games) =>
    games.toList()..sort((a, b) => b.savedAt.compareTo(a.savedAt));

/// An id for a game started at [now]: "2026-12-30 14-05-12-042".
String newGameId(DateTime now) {
  String pad(int n, [int width = 2]) => n.toString().padLeft(width, '0');
  return '${now.year}-${pad(now.month)}-${pad(now.day)} '
      '${pad(now.hour)}-${pad(now.minute)}-${pad(now.second)}-'
      '${pad(now.millisecond, 3)}';
}
