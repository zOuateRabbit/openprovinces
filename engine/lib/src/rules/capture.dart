import '../model/game_state.dart';
import '../model/match_state.dart';

/// Morale of a province just taken. (placeholder)
const capturedMorale = 20.0;

/// [state] after [army] entered [provinceId]'s city. If the province isn't
/// already its owner's and is undefended (no enemy army standing in that
/// city, no garrison), the army's owner takes it, with low morale.
/// Otherwise [state] comes back unchanged.
GameState captureIfFree(GameState state, Army army, String provinceId) {
  final province = state.provinces[provinceId]!;
  if (province.ownerId == army.ownerId) return state;

  final defended =
      troopCount(province.garrison) > 0 ||
      state.armies.any(
        (a) =>
            a.ownerId != army.ownerId &&
            a.roadId == null && // standing in a city, not passing on a road
            a.provinceId == provinceId,
      );
  if (defended) return state; // combat (step 9.3) decides that one

  return state.copyWith(
    provinces: {
      ...state.provinces,
      provinceId: ProvinceState(
        ownerId: army.ownerId,
        previousOwnerId: province.ownerId, // null if it was neutral
        morale: capturedMorale,
      ),
    },
  );
}
