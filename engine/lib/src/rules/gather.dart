import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';
import 'merge.dart';
import 'orders.dart';

/// [state] with [playerId]'s armies [armyIds] sent to [place] (a city, or a
/// spot on a road), each by its own fastest way, to merge there: the first
/// one there waits, the others join it as they come (see [mergeGathered]).
/// Armies with no way there stay out of it. An army leaves the order when
/// it is given another one, or breaks.
GameState orderGather(
  GameState state,
  GameMap map,
  String playerId,
  List<String> armyIds,
  Waypoint place,
) {
  final ids = armyIds.toSet();
  if (ids.length < 2) throw ArgumentError('It takes two armies to gather');
  // An id no other order uses now.
  final used = {for (final a in state.armies) ?a.gatherId};
  var n = 1;
  while (used.contains('gather-$n')) {
    n++;
  }
  var next = state;
  for (final id in ids) {
    final army = state.armies.where((a) => a.id == id).firstOrNull;
    final reachable =
        army == null || // the move below says what is wrong
        routeTo(army.copyWith(waypoints: const []), state, map, place) != null;
    next = switch (place) {
      Waypoint(:final provinceId?) => orderMove(
        next,
        map,
        playerId,
        id,
        provinceId,
      ),
      Waypoint(:final roadId?, :final km?) => orderMoveTo(
        next,
        map,
        playerId,
        id,
        roadId,
        km,
      ),
      _ => next,
    };
    if (!reachable) continue;
    next = next.copyWith(
      armies: [
        for (final a in next.armies) a.id == id ? a.withGather('gather-$n') : a,
      ],
    );
  }
  return next;
}

/// Whether [army] is at the end of its route, free to merge.
bool _arrived(GameState state, Army army) =>
    !army.moving &&
    army.path.isEmpty &&
    army.waypoints.isEmpty &&
    battleOf(state, army) == null;

/// [state] with the armies of each Gather order that have reached its place
/// merged (see [mergeArmies]); those fighting there merge after the battle.
/// The order ends when a single army of it is left.
GameState mergeGathered(GameState state, GameMap map) {
  var next = state;
  final orders = {
    for (final a in state.armies)
      if (a.gatherId case final id?) (ownerId: a.ownerId, id: id),
  };
  for (final order in orders) {
    List<Army> left() => [
      for (final a in next.armies)
        if (a.ownerId == order.ownerId && a.gatherId == order.id) a,
    ];
    final there = [
      for (final a in left())
        if (_arrived(next, a)) a,
    ];
    if (whyNotMerge(next, map, there) == null) {
      next = mergeArmies(next, map, order.ownerId, [
        for (final a in there) a.id,
      ]);
    }
    if (left() case [final last]) {
      next = next.copyWith(
        armies: [
          for (final a in next.armies) a.id == last.id ? a.withGather(null) : a,
        ],
      );
    }
  }
  return next;
}
