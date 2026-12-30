import '../game/open_game.dart';
import '../map/map_loader.dart';
import 'match_server.dart';
import 'online_backend.dart';

/// [match], read from [server] and caught up to now, to play online.
Future<OpenGame> openMatch(MatchServer server, MyMatch match) async {
  final map = await loadMap(match.mapId);
  final snapshot = await server.load(match.id);
  return (
    map: map,
    game: (
      gameId: match.id,
      state: OnlineBackend.present(snapshot, map, DateTime.now().toUtc()),
      playerId: match.playerId,
      mapAsset: match.mapId,
    ),
    backend: OnlineBackend(
      server: server,
      matchId: match.id,
      playerId: match.playerId,
      map: map,
      first: snapshot,
    ),
  );
}
