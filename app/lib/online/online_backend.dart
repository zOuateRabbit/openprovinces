import 'dart:async';

import 'package:engine/engine.dart';

import '../game/backend.dart';
import 'match_server.dart';

/// A match played online: the server has the truth, the clock and the
/// bots. The controller runs its copy meanwhile (so armies move smoothly);
/// every [poll] this asks whether the server has ticked, and if so shows
/// its state instead, caught up to now, with our orders it hasn't applied
/// yet applied again on top. Our orders go to the server; a refused one is
/// told to the player.
class OnlineBackend implements GameBackend {
  OnlineBackend({
    required this.server,
    required this.matchId,
    required this.playerId,
    required this.map,
    required MatchSnapshot first,
    this.poll = const Duration(seconds: 10),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _lastTick = first.updatedAt;

  final MatchServer server;
  final String matchId;
  final String playerId;
  final GameMap map;

  /// How often to ask whether the server has ticked.
  final Duration poll;
  final DateTime Function() _clock;

  /// The last tick we have shown (the server's real time).
  DateTime? _lastTick;

  /// Our orders the server hasn't applied (as far as we know), oldest
  /// first: each with its id once sent.
  final _pending = <({Order order, int? id})>[];

  Timer? _timer;
  bool _refreshing = false;
  bool _failing = false; // the last refresh failed (told once)
  void Function(GameState state)? _replace;
  void Function(String message)? _notice;

  @override
  bool get runsBots => false;
  @override
  bool get controlsTime => false;
  @override
  bool get canSave => false;

  /// [snapshot]'s state brought to real time [now]: advanced by the real
  /// time since its last tick × its speed, as the server will (without the
  /// bots: the server's tick runs them). A few minutes at most, should the
  /// server have stopped.
  static GameState present(MatchSnapshot snapshot, GameMap map, DateTime now) {
    final tick = snapshot.updatedAt;
    if (tick == null || !now.isAfter(tick)) return snapshot.state;
    var real = now.difference(tick);
    if (real > maxCatchUp) real = maxCatchUp;
    final speed = snapshot.state.settings.speed;
    return advance(snapshot.state, map, real * (24 * speed));
  }

  /// The most real time [present] catches up.
  static const maxCatchUp = Duration(minutes: 5);

  @override
  void start({
    required void Function(GameState state) replace,
    required void Function(String message) notice,
  }) {
    _replace = replace;
    _notice = notice;
    _timer = Timer.periodic(poll, (_) => refresh());
  }

  @override
  void gave(List<Order> orders) {
    for (final order in orders) {
      _pending.add((order: order, id: null));
      server
          .send(matchId, playerId, order)
          .then(
            (id) {
              final at = _pending.indexWhere((p) => identical(p.order, order));
              if (at >= 0) _pending[at] = (order: order, id: id);
            },
            onError: (Object e) {
              _pending.removeWhere((p) => identical(p.order, order));
              _notice?.call('Order not sent (${order.kind}): $e');
            },
          );
    }
  }

  /// If the server has ticked since we last looked: its state, caught up
  /// to now, with our orders it hasn't applied applied again, replaces
  /// the controller's. Refused orders are told. A failure (offline) waits
  /// for the next poll.
  Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final tick = await server.updatedAt(matchId);
      if (tick == null || tick == _lastTick) {
        _failing = false;
        return;
      }
      final snapshot = await server.load(matchId);
      final sent = [
        for (final p in _pending)
          if (p.id case final int id) id,
      ];
      final statuses = sent.isEmpty
          ? const <int, OrderStatus>{}
          : await server.statuses(sent);
      _lastTick = snapshot.updatedAt;
      final shown = snapshot.state.gameTime;
      _pending.removeWhere((p) {
        final s = p.id == null ? null : statuses[p.id];
        if (s == null) return false; // not sent yet, or not seen
        if (s.status == 'rejected') {
          _notice?.call('Order refused (${p.order.kind}): ${s.reason}');
          return true;
        }
        // Applied by a tick the snapshot includes: it's in the state.
        return s.status == 'applied' && !s.storyTime!.isAfter(shown);
      });
      var state = present(snapshot, map, _clock().toUtc());
      for (final p in _pending) {
        try {
          state = p.order.apply(state, map, playerId);
        } on Object {
          // No longer possible here: the server will say.
        }
      }
      _replace?.call(state);
      _failing = false;
    } on Object catch (e) {
      // Offline, or the server busy: the next poll tries again. Said once.
      if (!_failing) _notice?.call("Can't reach the server: $e");
      _failing = true;
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _replace = null;
    _notice = null;
  }
}
