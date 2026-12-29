import '../model/game_state.dart';
import '../model/match_state.dart';
import 'buildings.dart';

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

/// Money a gun costs per story day, in an army or kept in a city.
/// (placeholder)
const gunUpkeep = 20.0;

/// The share of its build cost a building costs per story day, for every
/// level it has. (placeholder: 1 %, so a level 1 factory costs 200 money
/// and 200 materials a day)
const buildingUpkeepShare = 0.01;

/// Money [playerId]'s guns cost per story day: those in their armies and
/// those kept in their cities.
double gunsUpkeepPerDay(GameState state, String playerId) {
  var guns = 0;
  for (final a in state.armies) {
    if (a.ownerId == playerId) guns += a.guns;
  }
  for (final p in state.provinces.values) {
    if (p.ownerId == playerId) guns += p.guns;
  }
  return gunUpkeep * guns;
}

/// What [playerId]'s buildings cost per story day: [buildingUpkeepShare]
/// of the build cost of every level they have. Damaged ones cost nothing.
Map<Resource, double> buildingsUpkeepPerDay(GameState state, String playerId) {
  final total = <Resource, double>{};
  for (final p in state.provinces.values) {
    if (p.ownerId != playerId) continue;
    for (final MapEntry(key: building, value: level) in p.levels.entries) {
      if (p.damaged.contains(building)) continue;
      for (var l = 1; l <= level; l++) {
        for (final MapEntry(key: r, value: amount) in levelCost(
          building,
          l,
        ).entries) {
          total[r] = (total[r] ?? 0) + amount * buildingUpkeepShare;
        }
      }
    }
  }
  return total;
}

/// [state] after [elapsed] story time of upkeep for buildings and guns.
/// Each nation pays its buildings first, all or nothing: when its stock
/// can't pay them, none of its buildings work (its cities are [unpaid])
/// until it can, and it pays nothing meanwhile. Then its guns take their
/// money from what's left; if short, nothing more happens (for now).
GameState payUpkeep(GameState state, Duration elapsed) {
  final days = elapsed.inMicroseconds / Duration.microsecondsPerDay;
  if (days == 0) return state;
  final stocks = {...state.stocks};
  final unpaid = <String>{}; // the players who couldn't pay their buildings
  for (final player in state.players) {
    final stock = {...?state.stocks[player.id]};
    final due = buildingsUpkeepPerDay(state, player.id);
    final paid = due.entries.every(
      (e) => (stock[e.key] ?? 0) >= e.value * days,
    );
    if (paid) {
      for (final MapEntry(key: r, value: perDay) in due.entries) {
        stock[r] = stock[r]! - perDay * days;
      }
    } else {
      unpaid.add(player.id);
    }
    final guns = gunsUpkeepPerDay(state, player.id) * days;
    final money = stock[Resource.money] ?? 0;
    stock[Resource.money] = money > guns ? money - guns : 0;
    stocks[player.id] = stock;
  }
  return state.copyWith(
    stocks: stocks,
    provinces: {
      for (final MapEntry(key: id, value: p) in state.provinces.entries)
        id: p.unpaid == unpaid.contains(p.ownerId)
            ? p
            : p.copyWith(unpaid: unpaid.contains(p.ownerId)),
    },
  );
}
