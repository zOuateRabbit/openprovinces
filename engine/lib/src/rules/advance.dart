import '../model/game_map.dart';
import '../model/game_state.dart';
import 'capture.dart';
import 'movement.dart';
import 'recruitment.dart';

/// The match after [elapsed] story time: every army has marched, the cities
/// they entered are taken if free, provinces have recruited, and the clock
/// has moved on. The state given is left unchanged.
///
/// MVP: movement, capture and recruitment. Combat and morale join here one
/// by one (step 9), processed as events in time order.
GameState advance(GameState state, GameMap map, Duration elapsed) {
  if (map.id != state.mapId) {
    throw ArgumentError('State is for map ${state.mapId}, not ${map.id}');
  }

  // 1. Every army marches.
  final moves = [for (final a in state.armies) advanceArmy(a, map, elapsed)];
  var next = state.copyWith(
    gameTime: state.gameTime.add(elapsed),
    armies: [for (final m in moves) m.army],
  );

  // 2. Every city entered is taken if free, army by army in list order.
  //    (Strict time order between events comes with combat.)
  for (final m in moves) {
    for (final provinceId in m.entered) {
      next = captureIfFree(next, m.army, provinceId);
    }
  }

  // 3. Every owned province recruits.
  return recruit(next, map, elapsed);
}
