import '../model/events.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';
import 'guns.dart';

/// Morale of a province just taken. (placeholder)
const capturedMorale = 20.0;

/// [state] after [army] entered [provinceId]'s city. If the province isn't
/// already its owner's and is undefended (no enemy army standing in that
/// city, no garrison), the army's owner takes it, with low morale, and the
/// event is recorded at story time [at] (default: now). Otherwise [state]
/// comes back unchanged.
GameState captureIfFree(
  GameState state,
  Army army,
  String provinceId, {
  DateTime? at,
}) {
  final province = state.provinces[provinceId]!;
  if (province.ownerId == army.ownerId) return state;

  // Defended: a battle decides that one.
  if (hasEnemiesIn(state, provinceId, army.ownerId)) return state;

  return state
      .copyWith(
        provinces: {
          ...state.provinces,
          // Its buildings damaged, its construction lost.
          provinceId: province.takenBy(
            ownerId: army.ownerId,
            previousOwnerId: province.ownerId, // null if it was neutral
            morale: capturedMorale,
            guns: capturedGuns(province),
          ),
        },
      )
      .withEvents([
        ProvinceCaptured(
          at ?? state.gameTime,
          provinceId,
          army.ownerId,
          province.ownerId,
        ),
      ]);
}
