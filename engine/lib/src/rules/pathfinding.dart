import '../model/game_map.dart';
import '../model/game_state.dart';
import 'road_control.dart';

/// The fastest roads from [from] to [to] for an army of [playerId]'s, or
/// null if [to] can't be reached (Dijkstra's algorithm). A road's cost is
/// its [roadCost]: its travel time at any speed, with its stretches as they
/// are now. An empty list means [from] is [to].
List<String>? findPath(
  GameState state,
  GameMap map,
  String playerId,
  String from,
  String to,
) {
  if (!map.hasProvince(from)) throw ArgumentError('No province $from');
  if (!map.hasProvince(to)) throw ArgumentError('No province $to');

  final cost = <String, double>{from: 0}; // best so far; absent = not reached
  final cameBy = <String, Road>{}; // the road each province was reached by
  final done = <String>{}; // finalised provinces

  while (true) {
    // The cheapest province reached but not finalised yet (a simple scan:
    // fast enough for maps of a few hundred provinces).
    String? current;
    for (final MapEntry(key: province, value: c) in cost.entries) {
      if (done.contains(province)) continue;
      if (current == null || c < cost[current]!) current = province;
    }
    if (current == null) return null; // nothing left to explore: unreachable
    if (current == to) break; // the destination is finalised
    done.add(current);

    // Would going through [current] be cheaper for its neighbours?
    for (final road in map.roadsOf(current)) {
      final next = road.otherEnd(current);
      if (done.contains(next)) continue;
      final viaCurrent =
          cost[current]! + roadCost(state, road, playerId, 0, road.length);
      if (viaCurrent < (cost[next] ?? double.infinity)) {
        cost[next] = viaCurrent;
        cameBy[next] = road;
      }
    }
  }

  // Walk back from [to] to [from] along cameBy, then reverse.
  final path = <String>[];
  var province = to;
  while (province != from) {
    final road = cameBy[province]!;
    path.add(road.id);
    province = road.otherEnd(province);
  }
  return path.reversed.toList();
}

/// The cost for an army of [playerId]'s to follow [path] (road ids): the
/// sum of its roads' [roadCost], the same measure findPath minimises.
double pathCost(
  GameState state,
  GameMap map,
  String playerId,
  List<String> path,
) => path.fold(0.0, (sum, id) {
  final road = map.road(id);
  return sum + roadCost(state, road, playerId, 0, road.length);
});
