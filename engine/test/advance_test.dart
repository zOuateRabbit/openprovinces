import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game where Westmark's army has just left on r2 (50 km to
  /// Midvale) and Eastholm's army stands in its city.
  GameState marching() {
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
    );
    return state.copyWith(
      armies: [state.armies[0].startRoad('r2', []), state.armies[1]],
    );
  }

  test('the clock moves on', () {
    final after = advance(marching(), map, const Duration(days: 1));
    expect(after.gameTime, DateTime.utc(1914, 6, 2));
  });

  test('a moving army moves, a standing one does not', () {
    final after = advance(marching(), map, const Duration(days: 1));
    expect(after.armies[0].progress, closeTo(0.5, 1e-9)); // 25 of 50 km
    expect(after.armies[1].provinceId, 'E');
    expect(after.armies[1].roadId, isNull);
  });

  test('the state given is left unchanged', () {
    final before = marching();
    advance(before, map, const Duration(days: 1));
    expect(before.gameTime, DateTime.utc(1914, 6, 1));
    expect(before.armies[0].progress, 0);
  });

  test('frame-sized steps add up to the same as one big step', () {
    // 1 story hour as 9000 steps of 0.4 s: 1× speed at 60 frames per second.
    var state = marching();
    for (var i = 0; i < 9000; i++) {
      state = advance(state, map, const Duration(milliseconds: 400));
    }
    // 25 km/day for 1/24 day = 1.04 km of 50: progress 1/48.
    expect(state.armies[0].progress, closeTo(1 / 48, 1e-9));
  });

  test('a state advanced with the wrong map throws', () {
    final other = GameMap(id: 'other', name: 'Other', provinces: [], roads: []);
    expect(
      () => advance(marching(), other, const Duration(days: 1)),
      throwsArgumentError,
    );
  });
}
