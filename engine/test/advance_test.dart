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
    final after = advance(marching(), map, const Duration(hours: 6));
    expect(after.armies[0].progress, closeTo(6.25 / 15, 1e-9)); // of 15 km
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
    // 25 km/day for 1/24 day = 1.04 km of 15.
    expect(state.armies[0].progress, closeTo(25 / 24 / 15, 1e-9));
  });

  test('one long advance gives the same as hour by hour', () {
    var hourly = marching();
    for (var h = 0; h < 72; h++) {
      hourly = advance(hourly, map, const Duration(hours: 1));
    }
    final once = advance(marching(), map, const Duration(days: 3));
    expect(once.gameTime, hourly.gameTime);
    expect(once.armies[0].provinceId, hourly.armies[0].provinceId);
    expect(once.armies[0].progress, closeTo(hourly.armies[0].progress, 1e-9));
    for (final id in once.provinces.keys) {
      expect(once.provinces[id]!.ownerId, hourly.provinces[id]!.ownerId);
      expect(once.provinces[id]!.garrison, hourly.provinces[id]!.garrison);
    }
    expect(once.events.length, hourly.events.length);
  });

  test('in a long advance, a city taken early produces for the rest', () {
    // Westmark's army reaches Midvale (7.5 km on its own road, 7.5 km at
    // 80%) after 16h12, in one 1-day advance: taken then, it produces for
    // the rest of the day, on top of Westmark's own 9k money a day.
    final start = marching();
    final after = advance(start, map, const Duration(days: 1));
    final captured = after.events.whereType<ProvinceCaptured>().single;
    expect(captured.provinceId, 'C');
    expect(
      captured.time
          .difference(DateTime.utc(1914, 6, 1, 16, 12))
          .inMinutes
          .abs(),
      lessThanOrEqualTo(60), // within the slice it happened in
    );
    final earned =
        after.stockOf('p1', Resource.money) -
        start.stockOf('p1', Resource.money);
    expect(earned, greaterThan(9000 + 40));
  });

  test('a state advanced with the wrong map throws', () {
    final other = GameMap(id: 'other', name: 'Other', provinces: [], roads: []);
    expect(
      () => advance(marching(), other, const Duration(days: 1)),
      throwsArgumentError,
    );
  });
}
