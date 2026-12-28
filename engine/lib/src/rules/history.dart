import '../model/game_state.dart';
import '../model/match_state.dart';

/// [state] with a snapshot of every player at story time [time] added to
/// its history: men in armies and in garrisons, provinces owned, and the
/// national stock. A player who has lost everything shows at 0.
GameState takeSnapshot(GameState state, DateTime time) {
  final rows = [
    for (final player in state.players)
      PlayerDay(
        time: time,
        playerId: player.id,
        armyMen: state.armies
            .where((a) => a.ownerId == player.id)
            .fold(0, (n, a) => n + troopCount(a.units)),
        garrisonMen: state.provinces.values
            .where((p) => p.ownerId == player.id)
            .fold(0, (n, p) => n + troopCount(p.garrison)),
        provinces: state.provinces.values
            .where((p) => p.ownerId == player.id)
            .length,
        stock: {
          for (final r in Resource.values) r: state.stockOf(player.id, r),
        },
      ),
  ];
  return state.copyWith(history: [...state.history, ...rows]);
}
