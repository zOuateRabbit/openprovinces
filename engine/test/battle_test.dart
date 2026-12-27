import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game: Westmark (p1) owns A and B, Eastholm (p2) owns E and D,
  /// Midvale (C) is neutral. Each capital has a garrison and one army.
  GameState game() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    extraOwners: {'B': 'p1', 'D': 'p2'},
  );

  /// [state] with army [armyId] standing in [provinceId]'s city.
  GameState placed(GameState state, String armyId, String provinceId) =>
      state.copyWith(
        armies: [
          for (final a in state.armies)
            a.id == armyId ? a.enterCity(provinceId) : a,
        ],
      );

  /// Westmark's army sent to [destination], then [days] of advance, one
  /// story hour at a time.
  GameState sendWest(GameState state, String destination, int days) {
    var next = orderMove(state, map, 'p1', 'army-1', destination);
    for (var h = 0; h < days * 24; h++) {
      next = advance(next, map, const Duration(hours: 1));
    }
    return next;
  }

  test('an army reaching a garrisoned enemy city stops and fights', () {
    // Southfen (p2) has recruited a garrison long before the army arrives.
    final state = sendWest(game(), 'D', 5);
    final army = state.armies[0];
    expect(army.provinceId, 'D');
    expect(army.roadId, isNull);
    expect(state.battles.map((b) => b.provinceId), ['D']);
  });

  test('an army passing through a defended city stops there, keeping its '
      'route', () {
    // Eastholm's army waits in Midvale, on Westmark's way to Eastholm.
    final state = sendWest(placed(game(), 'army-2', 'C'), 'E', 5);
    final army = state.armies[0];
    expect(army.provinceId, 'C');
    expect(army.roadId, isNull);
    expect(army.moving, isFalse);
    expect(army.path, ['r7']); // still on its way to Eastholm
    expect(state.provinces['C']!.ownerId, isNull); // not taken
    expect(state.battles.map((b) => b.provinceId), ['C']);
  });

  test('an undefended city is taken without a battle', () {
    final state = sendWest(game(), 'C', 3);
    expect(state.provinces['C']!.ownerId, 'p1');
    expect(state.battles, isEmpty);
  });

  test('enemy armies standing in the same city start a battle', () {
    final state = placed(placed(game(), 'army-1', 'C'), 'army-2', 'C');
    final after = startBattles(state);
    expect(after.battles, hasLength(1));
    final battle = after.battles.single;
    expect(battle.provinceId, 'C');
    expect(battle.startedAt, state.gameTime);
    expect(battle.nextStepAt, state.gameTime); // first step at once
    expect(startBattles(after).battles, hasLength(1)); // not started twice
  });

  test('a city holding only one side has no battle', () {
    // Each capital holds its own garrison and army: one side each.
    expect(startBattles(game()).battles, isEmpty);
  });
}
