import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game: Westmark (p1) owns A and B, its army-1 stands in A.
  GameState game() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    extraOwners: {'B': 'p1'},
  );

  Army army1(GameState state) =>
      state.armies.firstWhere((a) => a.id == 'army-1');

  /// [state] with army-1 at [morale].
  GameState withMorale(GameState state, double morale) => state.copyWith(
    armies: [
      for (final a in state.armies)
        a.id == 'army-1' ? a.copyWith(morale: morale) : a,
    ],
  );

  /// army-1 on a forced march from A to B (about 21 km: 13h35 forced).
  GameState forcedToB(GameState state) => orderMove(
    setForcedMarch(state, 'p1', 'army-1', true),
    map,
    'p1',
    'army-1',
    'B',
  );

  test('a forced march is 1.5 times as fast', () {
    final normal = orderMove(game(), map, 'p1', 'army-1', 'B');
    final forced = forcedToB(game());
    expect(armySpeed(army1(forced)), armySpeed(army1(normal)) * 1.5);
    expect(
      daysToArrive(army1(forced), forced, map),
      closeTo(daysToArrive(army1(normal), normal, map) / 1.5, 1e-9),
    );
  });

  test('it costs 15 morale a day, and ends at the route\'s end', () {
    var state = advance(forcedToB(game()), map, const Duration(hours: 12));
    expect(army1(state).morale, closeTo(92.5, 1e-6));
    expect(army1(state).forcedMarch, isTrue);

    // In B after about 13h35: no longer forcing, resting from there.
    state = advance(state, map, const Duration(hours: 2));
    expect(army1(state).roadId, isNull);
    expect(army1(state).provinceId, 'B');
    expect(army1(state).forcedMarch, isFalse);
    expect(army1(state).morale, lessThan(92.5)); // 8.5 lost, a little rest
  });

  test('at morale 30 it is exhausted: it marches on at a normal pace', () {
    // 5 points: exhausted after 8 hours, before reaching B.
    var state = forcedToB(withMorale(game(), 35));
    state = advance(state, map, const Duration(hours: 9));
    expect(army1(state).morale, 30);
    expect(army1(state).forcedMarch, isFalse);
    expect(army1(state).moving, isTrue);
    expect(
      state.events.whereType<ArmyExhausted>().single.armyName,
      army1(state).name,
    );
  });

  test('an army at 30 or below is too tired to start one', () {
    final state = withMorale(game(), 30);
    final after = setForcedMarch(state, 'p1', 'army-1', true);
    expect(army1(after).forcedMarch, isFalse);
  });

  test('set before a route, it lasts until the end of the next one', () {
    var state = setForcedMarch(game(), 'p1', 'army-1', true);
    state = advance(state, map, const Duration(hours: 3));
    expect(army1(state).forcedMarch, isTrue);
    expect(army1(state).morale, 100); // standing: no cost
  });

  test('Stop ends it', () {
    var state = advance(forcedToB(game()), map, const Duration(hours: 3));
    state = orderStop(state, 'p1', 'army-1');
    expect(army1(state).forcedMarch, isFalse);
  });

  test('only the owner may order it', () {
    expect(
      () => setForcedMarch(game(), 'p2', 'army-1', true),
      throwsStateError,
    );
  });
}
