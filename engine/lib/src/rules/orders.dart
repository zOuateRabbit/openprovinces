import 'dart:math';

import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';
import 'pathfinding.dart';

/// [state] with army [armyId] sent to province [destination] along the
/// fastest route. Only the army's owner, [playerId], may order it. If no
/// route exists, [state] comes back unchanged.
GameState orderMove(
  GameState state,
  GameMap map,
  String playerId,
  String armyId,
  String destination,
) {
  final army = _ownArmy(state, playerId, armyId);
  var routed = _route(army, map, destination);
  if (routed == null) return state;
  // Leaving a battle by order costs morale.
  if (_inBattle(state, army) && routed.roadId != null) {
    routed = routed.copyWith(morale: max(0.0, routed.morale - pullOutMorale));
  }
  return _replace(state, routed);
}

/// Whether [army] stands in a city where a battle is going on.
bool _inBattle(GameState state, Army army) =>
    army.roadId == null &&
    state.battles.any((b) => b.provinceId == army.provinceId);

/// [state] with army [armyId] halted where it is on its road.
GameState orderStop(GameState state, String playerId, String armyId) {
  final army = _ownArmy(state, playerId, armyId);
  if (!army.moving) return state;
  return _replace(state, army.copyWith(moving: false, path: const []));
}

/// [army] on its way to [destination], or null if there is no route.
Army? _route(Army army, GameMap map, String destination) {
  final roadId = army.roadId;

  // In a city: the fastest path from here.
  if (roadId == null) {
    final path = findPath(map, army.provinceId, destination);
    if (path == null) return null;
    if (path.isEmpty) return army; // already there
    return army.startRoad(path.first, path.sublist(1));
  }

  // On a road: compare going ahead with turning back.
  final road = map.road(roadId);
  final ahead = road.otherEnd(army.provinceId);
  final behind = army.provinceId;
  final pathAhead = findPath(map, ahead, destination);
  final pathBack = findPath(map, behind, destination);
  if (pathAhead == null || pathBack == null) return null;

  final roadCost = road.length / road.quality;
  final costAhead = (1 - army.progress) * roadCost + pathCost(map, pathAhead);
  final costBack = army.progress * roadCost + pathCost(map, pathBack);

  if (costAhead <= costBack) {
    return army.copyWith(moving: true, path: pathAhead);
  }
  // Turning back: the army now "comes from" the far end, and has already
  // walked the rest of the road from there.
  return army.copyWith(
    provinceId: ahead,
    progress: 1 - army.progress,
    moving: true,
    path: pathBack,
  );
}

/// The army [armyId], checked to belong to [playerId].
Army _ownArmy(GameState state, String playerId, String armyId) {
  final army = state.armies.firstWhere(
    (a) => a.id == armyId,
    orElse: () => throw ArgumentError('No army $armyId'),
  );
  if (army.ownerId != playerId) {
    throw StateError('Army $armyId does not belong to $playerId');
  }
  return army;
}

/// [state] with [army] in place of the army with the same id.
GameState _replace(GameState state, Army army) => state.copyWith(
  armies: [for (final a in state.armies) a.id == army.id ? army : a],
);
