import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import '../rules/armies.dart';
import '../rules/battle.dart';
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

/// [state] with bot [playerId]'s orders given: the same orders a human
/// gives, through the same functions.
///
/// 1. **Raise**: each of its cities with [botRaiseAt] men or more in its
///    garrison, and no battle, puts all but [botReserve] of them into an
///    army: an idle one standing there, or a new one.
/// 2. **Expand**: each idle army (in a city, not fighting, morale at least
///    [botReadyMorale]) marches to the nearest city it can take: one that
///    isn't its owner's, that no other of its armies is heading for, and
///    whose defenders it outnumbers [botAttackRatio] times (see
///    [defenceOf]). If there is none, it stays.
GameState botOrders(GameState state, GameMap map, String playerId) {
  var next = _raise(state, playerId);

  // Cities already someone's target: not a second army there.
  final targets = {
    for (final a in next.armies)
      if (a.ownerId == playerId && a.moving) destinationOf(a, map),
  };
  final idle = [
    for (final a in next.armies)
      if (a.ownerId == playerId &&
          !a.moving &&
          a.roadId == null &&
          a.morale >= botReadyMorale &&
          battleOf(next, a) == null)
        a,
  ];
  for (final army in idle) {
    final target = _target(next, map, army, targets);
    if (target == null) continue;
    targets.add(target);
    next = orderMove(next, map, playerId, army.id, target);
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
  final strength = troopCount(army.units) * army.morale / 100;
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
/// men × morale of its garrison and of every other player's army standing
/// in the city, times the city and terrain bonus if it has an owner (as in
/// a battle, before luck). 0 for an empty neutral city.
double defenceOf(
  GameState state,
  GameMap map,
  String provinceId,
  String playerId,
) {
  final province = state.provinces[provinceId]!;
  var strength = troopCount(province.garrison) * province.morale / 100;
  for (final a in state.armies) {
    if (a.ownerId != playerId &&
        a.roadId == null &&
        a.provinceId == provinceId) {
      strength += troopCount(a.units) * a.morale / 100;
    }
  }
  if (province.ownerId == null) return strength;
  return strength * cityBonus * terrainBonus[map.province(provinceId).terrain]!;
}
