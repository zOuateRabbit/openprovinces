import '../model/game_state.dart';
import '../model/match_state.dart';

/// Food a man in an army eats per story day. (placeholder: 1, so amounts
/// read directly: a 10k army eats 10k food a day)
const foodPerManPerDay = 1.0;

/// Morale a nation's armies lose per story day with no food at all.
/// (placeholder)
const hungerMoralePerDay = 10.0;

/// Food [playerId]'s armies eat per story day (garrisons are fed by their
/// city).
double foodUpkeepPerDay(GameState state, String playerId) =>
    foodPerManPerDay *
    state.armies
        .where((a) => a.ownerId == playerId)
        .fold(0, (n, a) => n + troopCount(a.units));

/// [state] after [elapsed] story time of upkeep: each nation's armies eat
/// from its food stock. What the stock can't cover makes them hungry: they
/// lose [hungerMoralePerDay] × the share of food missing, per day.
GameState feedArmies(GameState state, Duration elapsed) {
  final days = elapsed.inMicroseconds / Duration.microsecondsPerDay;
  if (days == 0) return state;
  final stocks = {...state.stocks};
  final hunger = <String, double>{}; // morale each player's armies lose
  for (final p in state.players) {
    final eaten = foodUpkeepPerDay(state, p.id) * days;
    if (eaten == 0) continue;
    final food = state.stockOf(p.id, Resource.food);
    final missing = eaten > food ? (eaten - food) / eaten : 0.0;
    stocks[p.id] = {
      ...?state.stocks[p.id],
      Resource.food: food > eaten ? food - eaten : 0,
    };
    if (missing > 0) hunger[p.id] = hungerMoralePerDay * missing * days;
  }
  return state.copyWith(
    stocks: stocks,
    armies: [
      for (final a in state.armies)
        if (hunger[a.ownerId] case final loss?)
          a.copyWith(morale: (a.morale - loss).clamp(0.0, 100.0))
        else
          a,
    ],
  );
}
