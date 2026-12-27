import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';
import 'capture.dart';
import 'movement.dart';
import 'pathfinding.dart';
import 'recruitment.dart';

/// The match after [elapsed] story time: every army has marched, the cities
/// they entered are taken if free (armies stop at defended ones), battles
/// have started and fought, provinces have recruited, and the clock has
/// moved on. The state given is left unchanged.
///
/// MVP: movement, capture, battles and recruitment. Morale and the rest
/// join here one by one (step 9), processed as events in time order.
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

  // 2. Cities entered, army by army in list order, each army's in the order
  //    it entered them: a defended city halts the army there (it keeps its
  //    route for after the battle); a free one is taken.
  //    (Strict time order between armies comes later.)
  for (final (i, m) in moves.indexed) {
    for (final provinceId in m.entered) {
      if (hasEnemiesIn(next, provinceId, m.army.ownerId)) {
        next = _halt(next, map, state.armies[i], provinceId);
        break; // the cities after this one were never reached
      }
      next = captureIfFree(next, m.army, provinceId);
    }
  }

  // 3. A battle starts wherever enemies now stand together, and every
  //    battle fights the hourly steps that are due (a new one: its first
  //    at once).
  next = fightBattles(startBattles(next), map);

  // 4. Every owned province recruits.
  return recruit(next, map, elapsed);
}

/// [state] with [before] (the army as it was before marching) stopped in
/// [provinceId]'s city, still holding the route to where it was going.
GameState _halt(GameState state, GameMap map, Army before, String provinceId) {
  final destination = destinationOf(before, map);
  final halted = before
      .enterCity(provinceId)
      .copyWith(path: findPath(map, provinceId, destination) ?? const []);
  return state.copyWith(
    armies: [for (final a in state.armies) a.id == before.id ? halted : a],
  );
}
