import '../model/game_state.dart';
import '../model/match_state.dart';

/// Whether [provinceId]'s city holds troops hostile to [playerId]: a
/// garrison of another player, or another player's army standing there.
/// (An unowned garrison is not a side, see [sidesIn].)
bool hasEnemiesIn(GameState state, String provinceId, String playerId) {
  final province = state.provinces[provinceId]!;
  final owner = province.ownerId;
  if (owner != null && owner != playerId && troopCount(province.garrison) > 0) {
    return true;
  }
  return state.armies.any(
    (a) =>
        a.ownerId != playerId &&
        a.roadId == null && // standing in the city, not passing on a road
        a.provinceId == provinceId,
  );
}

/// The players with troops in [provinceId]'s city: the garrison's owner
/// (if it has men) and the owners of the armies standing there.
Set<String> sidesIn(GameState state, String provinceId) {
  final province = state.provinces[provinceId]!;
  return {
    if (province.ownerId != null && troopCount(province.garrison) > 0)
      province.ownerId!,
    for (final a in state.armies)
      if (a.roadId == null && a.provinceId == provinceId) a.ownerId,
  };
}

/// [state] with a battle in every city that holds two or more sides and has
/// none yet. Its first step is due at once.
GameState startBattles(GameState state) {
  final fighting = {for (final b in state.battles) b.provinceId};
  final started = [
    for (final provinceId in state.provinces.keys)
      if (!fighting.contains(provinceId) &&
          sidesIn(state, provinceId).length >= 2)
        Battle(
          provinceId: provinceId,
          startedAt: state.gameTime,
          nextStepAt: state.gameTime,
        ),
  ];
  if (started.isEmpty) return state;
  return state.copyWith(battles: [...state.battles, ...started]);
}
