import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openprovinces/online/match_server.dart';
import 'package:openprovinces/online/online_backend.dart';

void main() {
  late GameMap map;
  final start = DateTime.utc(1914, 6, 1);
  final noon = DateTime.utc(2026, 12, 30, 12);

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  /// Westmark (p1, us) against Eastholm (p2, a bot), at 60×.
  GameState game() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E', isBot: true),
    ],
    start: start,
    settings: const MatchSettings(speed: 1440),
  );

  String json(GameState s) => jsonEncode(gameStateToJson(s));

  group('present', () {
    test('caught up by the real time since the tick × speed, no bots', () {
      final now = noon.add(const Duration(seconds: 30)); // half a story day
      final shown = OnlineBackend.present(
        (state: game(), updatedAt: noon),
        map,
        now,
      );
      expect(
        json(shown),
        json(advance(game(), map, const Duration(hours: 12))),
      );
    });

    test('a few minutes at most; not ticked yet: as it is', () {
      final late = OnlineBackend.present(
        (state: game(), updatedAt: noon),
        map,
        noon.add(const Duration(hours: 3)),
      );
      expect(late.gameTime, start.add(const Duration(days: 5))); // 5 min
      final fresh = game();
      expect(
        OnlineBackend.present((state: fresh, updatedAt: null), map, noon),
        same(fresh),
      );
    });
  });

  group('refresh', () {
    late _FakeServer server;
    late OnlineBackend backend;
    late List<GameState> shown;
    late List<String> notes;

    setUp(() {
      server = _FakeServer((state: game(), updatedAt: noon));
      backend = OnlineBackend(
        server: server,
        matchId: 'm1',
        playerId: 'p1',
        map: map,
        first: server.snapshot,
        poll: const Duration(hours: 1), // the tests call refresh()
        clock: () => server.snapshot.updatedAt!,
      );
      shown = [];
      notes = [];
      backend.start(replace: shown.add, notice: notes.add);
      addTearDown(backend.dispose);
    });

    /// The server ticks: its state is now [state], at [at].
    void tick(GameState state, DateTime at) =>
        server.snapshot = (state: state, updatedAt: at);

    test('no new tick: nothing shown', () async {
      await backend.refresh();
      expect(shown, isEmpty);
    });

    test("a new tick: its state shown, with our orders it hasn't "
        'applied applied again', () async {
      const march = MarchOrder('army-1', 'C');
      backend.gave([march]);
      await pumpEventQueue(); // sent
      expect(server.sent.single.toJson(), march.toJson());

      final later = advance(game(), map, const Duration(minutes: 24));
      tick(later, noon.add(const Duration(minutes: 1)));
      await backend.refresh();
      expect(json(shown.single), json(march.apply(later, map, 'p1')));
    });

    test('applied by a tick we see: not applied again; refused: '
        'told, gone', () async {
      backend.gave([
        const MarchOrder('army-1', 'C'),
        const MarchOrder('army-2', 'E'), // Eastholm's
      ]);
      await pumpEventQueue();
      final later = advance(game(), map, const Duration(minutes: 24));
      server.status[1] = (
        status: 'applied',
        storyTime: later.gameTime,
        reason: null,
      );
      server.status[2] = (
        status: 'rejected',
        storyTime: null,
        reason: 'Army army-2 does not belong to p1',
      );
      tick(later, noon.add(const Duration(minutes: 1)));
      await backend.refresh();
      expect(json(shown.single), json(later)); // as the server has it
      expect(notes, [
        'Order refused (march): Army army-2 does not belong to p1',
      ]);

      // The next tick: nothing left to apply again.
      final next = advance(later, map, const Duration(minutes: 24));
      tick(next, noon.add(const Duration(minutes: 2)));
      await backend.refresh();
      expect(json(shown.last), json(next));
    });

    test('an order not sent: told, not applied again', () async {
      server.failSend = true;
      backend.gave([const MarchOrder('army-1', 'C')]);
      await pumpEventQueue();
      expect(notes.single, startsWith('Order not sent (march)'));
      final later = advance(game(), map, const Duration(minutes: 24));
      tick(later, noon.add(const Duration(minutes: 1)));
      await backend.refresh();
      expect(json(shown.single), json(later));
    });

    test('the server out of reach: told once, then back', () async {
      server.down = true;
      await backend.refresh();
      await backend.refresh();
      expect(notes, hasLength(1));
      expect(notes.single, startsWith("Can't reach the server"));
      server.down = false;
      tick(game(), noon.add(const Duration(minutes: 1)));
      await backend.refresh();
      expect(shown, hasLength(1));
    });
  });
}

/// A server in memory: its match is [snapshot]; orders sent get ids 1, 2…
class _FakeServer implements MatchServer {
  _FakeServer(this.snapshot);

  MatchSnapshot snapshot;
  final sent = <Order>[];
  final status = <int, OrderStatus>{};
  bool failSend = false;
  bool down = false;

  void _reach() {
    if (down) throw const SocketException('down');
  }

  @override
  Future<List<MyMatch>> myMatches() async => const [];

  @override
  Future<List<MyMatch>> openMatches() async => const [];

  @override
  Future<void> join(String matchId, String playerId) async {}

  @override
  Future<DateTime?> updatedAt(String matchId) async {
    _reach();
    return snapshot.updatedAt;
  }

  @override
  Future<MatchSnapshot> load(String matchId) async {
    _reach();
    return snapshot;
  }

  @override
  Future<int> send(String matchId, String playerId, Order order) async {
    if (failSend) throw const SocketException('down');
    sent.add(order);
    return sent.length;
  }

  @override
  Future<Map<int, OrderStatus>> statuses(List<int> ids) async => {
    for (final id in ids) id: ?status[id],
  };
}
