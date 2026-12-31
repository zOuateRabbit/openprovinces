import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';

import 'match_file.dart';

/// [match] after a tick at real time [now], without orders: see
/// [tickWithOrders].
ServerMatch tickMatch(ServerMatch match, GameMap map, DateTime now) =>
    tickWithOrders(match, map, now, const []).match;

/// An order waiting in the orders table: [body] (its JSON) given by
/// [playerId], arrived at real time [receivedAt].
typedef PendingOrder = ({
  int id,
  String playerId,
  Map<String, dynamic> body,
  DateTime receivedAt,
});

/// What a tick did with order [id]: applied at story time [storyTime], or
/// rejected for [reason] (then [storyTime] is null).
typedef OrderOutcome = ({int id, DateTime? storyTime, String? reason});

/// [match] after a tick at real time [now], and what became of [orders]:
/// advanced by the real time since its last tick × its speed (1× = 24
/// story minutes per real minute), the bots playing on the way. Each order
/// is given at its story moment (its arrival, turned into story time
/// likewise), oldest first: time stops there, it is applied, then time goes
/// on. One the rules refuse, or whose JSON is bad, is rejected; the others
/// go on. A match that is won stops at that moment, and refuses the orders
/// after it. Not ticked yet (a copied save): only stamped, it starts from now,
/// its orders given at once. A clock gone back: nothing moves, the orders
/// wait.
({ServerMatch match, List<OrderOutcome> outcomes}) tickWithOrders(
  ServerMatch match,
  GameMap map,
  DateTime now,
  List<PendingOrder> orders,
) {
  final last = match.updatedAt;
  if (last != null && !now.isAfter(last)) {
    return (match: match, outcomes: const []);
  }
  final start = match.state.gameTime;
  final factor = 24 * match.state.settings.speed;
  // A real time, turned into story time: from the last tick, up to now.
  DateTime storyAt(DateTime real) {
    if (last == null || !real.isAfter(last)) return start;
    final until = real.isBefore(now) ? real : now;
    return start.add(until.difference(last) * factor);
  }

  var state = match.state;
  final outcomes = <OrderOutcome>[];
  final sorted = [...orders]
    ..sort((a, b) {
      final byTime = a.receivedAt.compareTo(b.receivedAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
  for (final order in sorted) {
    final moment = storyAt(order.receivedAt);
    if (moment.isAfter(state.gameTime)) {
      state = advanceWithBots(state, map, moment.difference(state.gameTime));
    }
    try {
      state = Order.fromJson(order.body).give(state, map, order.playerId);
      outcomes.add((id: order.id, storyTime: state.gameTime, reason: null));
    } on FormatException catch (e) {
      outcomes.add((id: order.id, storyTime: null, reason: e.message));
    } on ArgumentError catch (e) {
      outcomes.add((id: order.id, storyTime: null, reason: '${e.message}'));
    } on StateError catch (e) {
      outcomes.add((id: order.id, storyTime: null, reason: e.message));
    }
  }
  final end = storyAt(now);
  if (end.isAfter(state.gameTime)) {
    state = advanceWithBots(state, map, end.difference(state.gameTime));
  }
  return (
    match: (map: match.map, updatedAt: now, state: state),
    outcomes: outcomes,
  );
}

/// What a tick did to one match, for the log: its [name] (its file, or its
/// id in the database), its story time before and after, how many orders
/// it [applied] and [rejected], or the [error] that left it untouched.
typedef TickResult = ({
  String name,
  DateTime? from,
  DateTime? to,
  int applied,
  int rejected,
  Object? error,
});

/// Reads the maps in [maps] by name (the map's name + ".json"), each once.
GameMap Function(String name) mapReader(Directory maps) {
  final loaded = <String, GameMap>{};
  return (name) => loaded[name] ??= GameMap.fromJson(
    jsonDecode(File('${maps.path}/$name.json').readAsStringSync())
        as Map<String, dynamic>,
  );
}

/// Ticks every match file ("*.json") in [matches] at real time [now],
/// their maps read from [maps]. Each file is written back whole or not at
/// all (a new file renamed over it), and one that fails leaves the others
/// ticking.
List<TickResult> tickFolder(Directory matches, Directory maps, DateTime now) {
  final mapNamed = mapReader(maps);
  final files =
      matches
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  return [
    for (final file in files)
      () {
        final name = file.uri.pathSegments.last;
        try {
          final match = matchFromJson(
            jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
          );
          final ticked = tickMatch(match, mapNamed(match.map), now);
          final temp = File('${file.path}.tmp')
            ..writeAsStringSync(jsonEncode(matchToJson(ticked)), flush: true);
          temp.renameSync(file.path);
          return (
            name: name,
            from: match.state.gameTime,
            to: ticked.state.gameTime,
            applied: 0,
            rejected: 0,
            error: null,
          );
        } catch (e) {
          return (
            name: name,
            from: null,
            to: null,
            applied: 0,
            rejected: 0,
            error: e,
          );
        }
      }(),
  ];
}
