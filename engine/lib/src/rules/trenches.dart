import '../model/game_state.dart';
import '../model/match_state.dart';

/// How long an army standing still on a road takes to dig in fully.
/// (placeholder)
const digTime = Duration(hours: 48);

/// What a fully dug-in army's cover is: range fire at it is divided by
/// this, and in a battle its strength is multiplied by it. ×1.5: −33 %,
/// like a hills city. (placeholder)
const trenchBonus = 1.5;

/// [army]'s cover from its trenches: 1 (none) up to [trenchBonus], evenly
/// with how far it has dug in.
double trenchCover(Army army) => 1 + (trenchBonus - 1) * army.dugIn;

/// [state] after [elapsed] story time of digging: every army standing still
/// on a road (in a battle there too) digs in, fully after [digTime]; one
/// marching, or in a city, has no trenches (0).
GameState digIn(GameState state, Duration elapsed) {
  final dug = elapsed.inMicroseconds / digTime.inMicroseconds;
  return state.copyWith(
    armies: [
      for (final a in state.armies)
        if (a.roadId != null && !a.moving)
          a.dugIn < 1 ? a.copyWith(dugIn: (a.dugIn + dug).clamp(0.0, 1.0)) : a
        else
          a.dugIn != 0 ? a.copyWith(dugIn: 0) : a,
    ],
  );
}
