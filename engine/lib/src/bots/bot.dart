import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import '../rules/guns.dart';
import '../rules/armies.dart';
import '../rules/battle.dart';
import '../rules/buildings.dart';
import '../rules/economy.dart';
import '../rules/upkeep.dart';
import '../rules/movement.dart';
import '../rules/orders.dart';
import '../rules/pathfinding.dart';

/// A city whose garrison has this many men turns most of them into an army.
/// (placeholder)
const botRaiseAt = 2000;

/// The share of a garrison a bot keeps in the city when it raises an army.
/// (placeholder)
const botReserve = 0.2;

/// A bot attacks a city only if its army is this many times stronger than
/// the defenders. (placeholder)
const botAttackRatio = 1.5;

/// A bot army rests until its morale is back to this before it sets out
/// again. (placeholder)
const botReadyMorale = 50.0;

/// How often bots look at the game and give orders, in story time: at
/// every multiple of it (00:00, 06:00...). (placeholder)
const botInterval = Duration(hours: 6);

/// Whether bots are due to think between story times [from] (included)
/// and [to] (not included): a multiple of [botInterval] falls in between.
/// So a match's first advance, from 00:00, counts.
bool botsDue(DateTime from, DateTime to) {
  final step = botInterval.inMicroseconds;
  final start = from.microsecondsSinceEpoch;
  // The first mark ≥ from. Story dates are before 1970 (negative), and
  // Dart's % is never negative, unlike ~/ which rounds toward zero.
  final firstMark = start + (step - start % step) % step;
  return firstMark < to.microsecondsSinceEpoch;
}

/// [state] with every bot's orders given (see [botOrders]), bot by bot in
/// player order; eliminated players give none.
GameState runBots(GameState state, GameMap map) {
  var next = state;
  for (final p in state.players) {
    if (p.isBot && !p.eliminated) next = botOrders(next, map, p.id);
  }
  return next;
}

/// [state] with bot [playerId]'s orders given: the same orders a human
/// gives, through the same functions.
///
/// 0. **Build**: repairs, a farm when food falls, recruitment offices, a
///    fortress in the capital (see [_build]).
/// 1. **Raise**: each of its cities with [botRaiseAt] men or more in its
///    garrison, and no battle, puts all but [botReserve] of them into an
///    army: an idle one standing there, or a new one.
/// 2. **Expand**: each idle army (in a city, not fighting, morale at least
///    [botReadyMorale]) marches to the nearest city it can take: one that
///    isn't its owner's, that no other of its armies is heading for, and
///    whose defenders it outnumbers [botAttackRatio] times (see
///    [defenceOf]). If there is none, it stays.
///
/// Before expanding, it **defends** (see [threatsTo]): its armies standing
/// in a threatened city stay there; and if one isn't held yet (garrison and
/// armies there weaker than the enemies marching on it), the nearest idle
/// army goes there, one per city, its capital first.
GameState botOrders(GameState state, GameMap map, String playerId) {
  var next = _raise(_build(state, map, playerId), playerId);
  bool idle(Army a) =>
      a.ownerId == playerId &&
      !a.moving &&
      a.roadId == null &&
      battleOf(next, a) == null;

  // 2. Defend.
  final threats = threatsTo(next, map, playerId);
  final held = {
    for (final a in next.armies)
      if (idle(a) && threats.containsKey(a.provinceId)) a.id,
  };
  final capitalId = next.players.firstWhere((p) => p.id == playerId).capitalId;
  final threatened = threats.keys.toList()
    ..sort((a, b) {
      if ((a == capitalId) != (b == capitalId)) return a == capitalId ? -1 : 1;
      return threats[b]!.compareTo(threats[a]!); // the biggest threat first
    });
  for (final city in threatened) {
    final defence = _ownDefence(next, map, city, playerId);
    if (defence >= threats[city]!) continue;
    final helper = _nearest(next, map, [
      for (final a in next.armies)
        if (idle(a) && !held.contains(a.id)) a,
    ], city);
    if (helper == null) continue;
    held.add(helper.id);
    next = orderMove(next, map, playerId, helper.id, city);
  }

  // 3. Expand. Cities already someone's target: not a second army there.
  final targets = {
    for (final a in next.armies)
      if (a.ownerId == playerId && a.moving) destinationOf(a, map),
  };
  final ready = [
    for (final a in next.armies)
      if (idle(a) && !held.contains(a.id) && a.morale >= botReadyMorale) a,
  ];
  for (final army in ready) {
    final target = _target(next, map, army, targets);
    if (target == null) continue;
    targets.add(target);
    next = orderMove(next, map, playerId, army.id, target);
  }
  return next;
}

/// [playerId]'s cities under threat, with the strength marching on each:
/// the men × morale of every enemy army whose route enters that city, when
/// it is more than the city's garrison alone could hold (with the city and
/// terrain bonus).
Map<String, double> threatsTo(GameState state, GameMap map, String playerId) {
  final incoming = <String, double>{};
  for (final a in state.armies) {
    if (a.ownerId == playerId || !a.moving) continue;
    for (final city in citiesAhead(a, map)) {
      if (state.provinces[city]!.ownerId != playerId) continue;
      incoming[city] =
          (incoming[city] ?? 0) + troopCount(a.units) * a.morale / 100;
    }
  }
  return {
    for (final MapEntry(key: city, value: strength) in incoming.entries)
      if (strength > _garrisonDefence(state, map, city)) city: strength,
  };
}

/// The cities [army] will enter on its route, in order: the end of the road
/// it is on, then of each road of its path (the last one only if it goes
/// all the way, not to a stop on that road).
List<String> citiesAhead(Army army, GameMap map) {
  final roads = [?army.roadId, ...army.path];
  var at = army.provinceId;
  final cities = [for (final r in roads) at = map.road(r).otherEnd(at)];
  if (army.stopKm != null && cities.isNotEmpty) cities.removeLast();
  return cities;
}

/// What [city]'s garrison alone is worth in a battle: men × morale, times
/// the city and terrain bonus.
double _garrisonDefence(GameState state, GameMap map, String city) {
  final province = state.provinces[city]!;
  return troopCount(province.garrison) *
      province.morale /
      100 *
      cityDefenceBonus(state, map, city);
}

/// What [city] is worth in a battle for its owner [playerId]: its garrison,
/// plus [playerId]'s armies standing there or marching to it, with the
/// city and terrain bonus.
double _ownDefence(GameState state, GameMap map, String city, String playerId) {
  var armies = 0.0;
  for (final a in state.armies) {
    if (a.ownerId != playerId) continue;
    final there = a.moving
        ? destinationOf(a, map) == city
        : a.roadId == null && a.provinceId == city;
    if (there) armies += troopCount(a.units) * a.morale / 100;
  }
  return _garrisonDefence(state, map, city) +
      armies * cityDefenceBonus(state, map, city);
}

/// The army of [armies] that reaches [city] fastest, or null if none can.
Army? _nearest(GameState state, GameMap map, List<Army> armies, String city) {
  Army? best;
  var bestCost = double.infinity;
  for (final a in armies) {
    final path = findPath(map, a.provinceId, city);
    if (path == null) continue;
    final cost = pathCost(map, path);
    if (cost < bestCost) {
      best = a;
      bestCost = cost;
    }
  }
  return best;
}

/// [state] after step 0 of [botOrders]: what [playerId] builds, in this
/// order, each if it can pay for it (and the city isn't busy):
/// 1. repairs of damaged recruitment offices;
/// 2. if its food is falling, a farm where it adds the most food;
/// 3. a recruitment office in each city without one;
/// 4. a fortress in its capital;
/// 5. repairs of its other damaged buildings.
GameState _build(GameState state, GameMap map, String playerId) {
  final own = [
    for (final MapEntry(key: id, value: p) in state.provinces.entries)
      if (p.ownerId == playerId) id,
  ];
  ProvinceState p(String id) => state.provinces[id]!;
  final capitalId = state.players.firstWhere((x) => x.id == playerId).capitalId;
  final foodNet =
      nationalProductionPerDay(state, map, playerId)[Resource.food]! -
      foodUpkeepPerDay(state, playerId);
  final farmAt = [
    for (final id in own)
      if (!p(id).buildings.contains(Building.farm)) id,
  ];
  farmAt.sort(
    (a, b) => productionPerDay(state, map, b)[Resource.food]!.compareTo(
      productionPerDay(state, map, a)[Resource.food]!,
    ),
  );
  final wishes = [
    for (final id in own)
      if (p(id).damaged.contains(Building.recruitmentOffice))
        (id, Building.recruitmentOffice),
    if (foodNet < 0 && farmAt.isNotEmpty) (farmAt.first, Building.farm),
    for (final id in own)
      if (!p(id).buildings.contains(Building.recruitmentOffice))
        (id, Building.recruitmentOffice),
    if (own.contains(capitalId)) (capitalId, Building.fortress),
    for (final id in own)
      for (final b in p(id).damaged)
        if (b != Building.recruitmentOffice) (id, b),
  ];
  var next = state;
  for (final (id, building) in wishes) {
    // Only what starts at once: a free city, and the stock pays it now
    // (bots queue nothing).
    final city = next.provinces[id]!;
    if (city.construction == null &&
        city.queue.isEmpty &&
        canPay(next, playerId, costOf(next, id, building)) &&
        buildProblem(next, playerId, id, building) == null) {
      next = orderBuild(next, playerId, id, building);
    }
  }
  return next;
}

/// [state] after step 1 of [botOrders]: armies raised or reinforced.
GameState _raise(GameState state, String playerId) {
  var next = state;
  for (final MapEntry(key: id, value: p) in state.provinces.entries) {
    if (p.ownerId != playerId || battleIn(next, id) != null) continue;
    final garrison = p.garrison['infantry'] ?? 0;
    if (garrison < botRaiseAt) continue;
    final men = (garrison * (1 - botReserve)).floor();
    final standing = next.armies.where(
      (a) =>
          a.ownerId == playerId &&
          a.roadId == null &&
          !a.moving &&
          a.provinceId == id,
    );
    next = standing.isEmpty
        ? raiseArmy(next, playerId, id, men)
        : reinforce(next, playerId, standing.first.id, men);
  }
  return next;
}

/// The nearest city [army] can take (see [botOrders]), or null. Every
/// city on the way must be one it could take too, or its owner's: a
/// defended city on the route would halt it there.
String? _target(GameState state, GameMap map, Army army, Set<String> taken) {
  final strength =
      (troopCount(army.units) + army.guns * gunWorth) * army.morale / 100;
  bool beatable(String id) =>
      state.provinces[id]!.ownerId == army.ownerId ||
      strength >= botAttackRatio * defenceOf(state, map, id, army.ownerId);
  String? best;
  var bestCost = double.infinity;
  for (final MapEntry(key: id, value: p) in state.provinces.entries) {
    if (p.ownerId == army.ownerId || taken.contains(id)) continue;
    if (!beatable(id)) continue;
    final path = findPath(map, army.provinceId, id);
    if (path == null) continue;
    // The cities passed through: every road's far end but the last.
    var at = army.provinceId;
    final passed = [
      for (final roadId in path) at = map.road(roadId).otherEnd(at),
    ]..removeLast();
    if (!passed.every(beatable)) continue;
    final cost = pathCost(map, path);
    if (cost < bestCost) {
      best = id;
      bestCost = cost;
    }
  }
  return best;
}

/// How strongly [provinceId] would be defended against [playerId] now:
/// (men + guns × gunWorth) × morale of its garrison (a neutral one too) and
/// of every other player's army standing in the city, times the city and
/// terrain bonus (as in a battle, before luck). 0 for an empty neutral
/// city.
double defenceOf(
  GameState state,
  GameMap map,
  String provinceId,
  String playerId,
) {
  final province = state.provinces[provinceId]!;
  var strength =
      (troopCount(province.garrison) + province.guns * gunWorth) *
      province.morale /
      100;
  for (final a in state.armies) {
    if (a.ownerId != playerId &&
        a.roadId == null &&
        a.provinceId == provinceId) {
      strength += (troopCount(a.units) + a.guns * gunWorth) * a.morale / 100;
    }
  }
  return strength * cityDefenceBonus(state, map, provinceId);
}
