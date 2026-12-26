import '../model/game_map.dart';
import '../model/game_state.dart';
import 'movement.dart';

/// The match after [elapsed] story time: every army has marched and the
/// clock has moved on. The state given is left unchanged.
///
/// MVP: movement only. Production, capture, combat and morale join here
/// one by one (step 9), processed as events in time order.
GameState advance(GameState state, GameMap map, Duration elapsed) {
  if (map.id != state.mapId) {
    throw ArgumentError('State is for map ${state.mapId}, not ${map.id}');
  }
  return state.copyWith(
    gameTime: state.gameTime.add(elapsed),
    armies: [for (final a in state.armies) advanceArmy(a, map, elapsed)],
  );
}
