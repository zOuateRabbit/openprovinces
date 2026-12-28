import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game starting at midnight: Westmark (p1) owns A and B, Eastholm
  /// (p2) owns E and D, Midvale (C) is neutral.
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

  /// [state] with one more army: [men] of [ownerId]'s, in [provinceId].
  GameState withArmy(
    GameState state,
    String ownerId,
    int men,
    String provinceId, {
    double morale = 100,
  }) => state.copyWith(
    armies: [
      ...state.armies,
      Army(
        id: 'army-9',
        name: 'Test Army',
        ownerId: ownerId,
        units: {'infantry': men},
        provinceId: provinceId,
        morale: morale,
      ),
    ],
  );

  /// [state] advanced [hours] story hours, one at a time.
  GameState hours(GameState state, int hours) {
    var next = state;
    for (var h = 0; h < hours; h++) {
      next = advance(next, map, const Duration(hours: 1));
    }
    return next;
  }

  test('marching into a free city: captured', () {
    final state = hours(orderMove(game(), map, 'p1', 'army-1', 'C'), 72);
    final captured = state.events.whereType<ProvinceCaptured>().single;
    expect(captured.provinceId, 'C');
    expect(captured.ownerId, 'p1');
    expect(captured.previousOwnerId, isNull); // it was neutral
  });

  test('a battle starting names its sides', () {
    final state = placed(placed(game(), 'army-1', 'C'), 'army-2', 'C');
    final started = advance(state, map, Duration.zero).events.first;
    expect(started, isA<BattleStarted>());
    expect((started as BattleStarted).provinceId, 'C');
    expect(started.playerIds, ['p1', 'p2']);
    expect(started.time, state.gameTime);
  });

  test("a recap at story midnight with the day's losses", () {
    // Starts at 18:00 (a battle lasts about a day), seen at 06:00.
    var state = hours(game(), 18);
    state = placed(placed(state, 'army-1', 'C'), 'army-2', 'C');
    state = advance(state, map, Duration.zero);
    state = hours(state, 12); // past the next midnight
    final recap = state.events.whereType<BattleDay>().single;
    expect(recap.time, DateTime.utc(1914, 6, 2)); // midnight
    expect(recap.day, 1);
    // Day 1 plus today so far: everything lost since the start.
    final battle = state.battles.single;
    expect(battle.day, 2);
    for (final p in ['p1', 'p2']) {
      expect(recap.losses[p]! + battle.lossesToday[p]!, battle.lossesTotal[p]);
    }
  });

  test('a battle won: ended with its winner, then the city captured', () {
    var state = game();
    state = state.copyWith(
      provinces: {
        ...state.provinces,
        'D': state.provinces['D']!.copyWith(garrison: {'infantry': 50}),
      },
    );
    state = advance(placed(state, 'army-1', 'D'), map, Duration.zero);
    state = advance(state, map, const Duration(hours: 1));
    expect(state.events.map((e) => e.runtimeType), [
      BattleStarted,
      BattleEnded,
      ProvinceCaptured,
    ]);
    final ended = state.events.whereType<BattleEnded>().single;
    expect(ended.winnerId, 'p1');
    expect(ended.losses['p2'], 50);
    final captured = state.events.whereType<ProvinceCaptured>().single;
    expect(captured.previousOwnerId, 'p2');
  });

  test('a broken army: where it retreats to', () {
    var state = placed(game(), 'army-1', 'C');
    state = withArmy(state, 'p2', 5000, 'C', morale: 20);
    state = advance(state, map, Duration.zero);
    final broke = state.events.whereType<ArmyBroke>().single;
    expect(broke.armyName, 'Test Army');
    expect(broke.ownerId, 'p2');
    expect(state.provinces[broke.retreatToId]!.ownerId, 'p2');
  });

  test('a surrendered army: how many men', () {
    var state = placed(game(), 'army-1', 'C');
    state = withArmy(state, 'p3', 5000, 'C', morale: 20); // p3: no province
    state = advance(state, map, Duration.zero);
    final surrendered = state.events.whereType<ArmySurrendered>().single;
    expect(surrendered.ownerId, 'p3');
    expect(surrendered.men, 5000); // broke at once, before any loss
  });

  test('an army fought to its last man: destroyed', () {
    var state = placed(game(), 'army-1', 'C');
    state = withArmy(state, 'p2', 50, 'C');
    state = hours(advance(state, map, Duration.zero), 1);
    final destroyed = state.events.whereType<ArmyDestroyed>().single;
    expect(destroyed.armyName, 'Test Army');
    expect(destroyed.provinceId, 'C');
  });
}
