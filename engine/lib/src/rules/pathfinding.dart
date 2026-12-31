import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'trains.dart';

/// Where a way can start: a city [army] can be in after [days], on a train
/// of gauge [train], or on foot (null).
typedef WayStart = ({String provinceId, RailGauge? train, double days});

/// A way found: from which city, along which roads, in how many story days
/// (those to get to that city included).
typedef Way = ({String from, List<String> path, double days});

/// The fastest roads from [from] to [to] for [army], and the story days it
/// takes, on foot or by train where that is faster (see trains.dart), with
/// the roads as they are now; null if [to] can't be reached. An empty path
/// means [from] is [to]. [train]: the gauge of the train it is on at
/// [from], if any.
Way? findPath(
  GameState state,
  GameMap map,
  Army army,
  String from,
  String to, {
  RailGauge? train,
}) =>
    findWay(state, map, army, [(provinceId: from, train: train, days: 0)], to);

/// The fastest way for [army] to [to] from any of [starts] (on a tie, the
/// first), or null if there is none. Dijkstra's algorithm, where being in a
/// city on foot and being there on a train of either gauge are different
/// places: the train may go on, without boarding again.
Way? findWay(
  GameState state,
  GameMap map,
  Army army,
  List<WayStart> starts,
  String to,
) {
  for (final id in [for (final s in starts) s.provinceId, to]) {
    if (!map.hasProvince(id)) throw ArgumentError('No province $id');
  }
  final days = <_Place, double>{}; // best so far; absent = not reached
  final cameBy = <_Place, ({_Place from, Road road})>{};
  final done = <_Place>{}; // finalised places
  for (final s in starts) {
    final place = (s.provinceId, s.train);
    if (s.days < (days[place] ?? double.infinity)) days[place] = s.days;
  }

  _Place end;
  while (true) {
    // The nearest place reached but not finalised yet (a simple scan: fast
    // enough for maps of a few hundred provinces).
    _Place? current;
    for (final MapEntry(key: place, value: d) in days.entries) {
      if (done.contains(place)) continue;
      if (current == null || d < days[current]!) current = place;
    }
    if (current == null) return null; // nothing left to explore: unreachable
    if (current.$1 == to) {
      end = current; // the destination is finalised
      break;
    }
    done.add(current);

    // Would going through [current] be faster for its neighbours?
    final (city, train) = current;
    for (final road in map.roadsOf(city)) {
      final next = road.otherEnd(city);
      final along = daysAlong(
        state,
        road,
        army,
        from: city,
        train: train == null ? null : 0,
        trainGauge: train,
      );
      for (final (place, d) in [
        ((next, null), along.onFoot),
        ((next, along.gauge), along.byTrain),
      ]) {
        if (d.isInfinite || done.contains(place)) continue;
        final viaCurrent = days[current]! + d;
        if (viaCurrent < (days[place] ?? double.infinity)) {
          days[place] = viaCurrent;
          cameBy[place] = (from: current, road: road);
        }
      }
    }
  }

  // Walk back from [to] to the start along cameBy, then reverse.
  final path = <String>[];
  var place = end;
  for (var came = cameBy[place]; came != null; came = cameBy[place]) {
    path.add(came.road.id);
    place = came.from;
  }
  return (from: place.$1, path: path.reversed.toList(), days: days[end]!);
}

/// A city, and the gauge of the train the army is there on (null: on foot).
typedef _Place = (String provinceId, RailGauge? train);
