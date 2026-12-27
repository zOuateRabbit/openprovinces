import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  Army armyOn(String from, String? roadId, double progress) => Army(
    id: 'a',
    name: 'Test Army',
    ownerId: 'p1',
    units: {'infantry': 10},
    provinceId: from,
    roadId: roadId,
    progress: progress,
  );

  void expectPoint(Point p, double x, double y) {
    expect(p.x, closeTo(x, 0.01));
    expect(p.y, closeTo(y, 0.01));
  }

  test('an army in a city is at the city', () {
    expectPoint(positionOf(armyOn('C', null, 0), map), 50, 50);
  });

  test('halfway along a straight road', () {
    // r2: Westmark (0, 50) -> Midvale (50, 50).
    expectPoint(positionOf(armyOn('A', 'r2', 0.5), map), 25, 50);
  });

  test('a road taken from its other end is walked backwards', () {
    // r2 from Midvale: a quarter of 50 km towards Westmark.
    expectPoint(positionOf(armyOn('C', 'r2', 0.25), map), 37.5, 50);
  });

  test('on a curved road, past the bend', () {
    // r8: Southfen (50, 100) -> bend (85, 95) -> Eastholm (100, 50).
    // Half of 82.79 km is 41.40 km: 6.04 km into the second segment.
    expectPoint(positionOf(armyOn('D', 'r8', 0.5), map), 86.91, 89.27);
  });

  test('battleSpot: a road battle at its km, a city battle at the city', () {
    final road = Battle(
      id: 'road:x',
      provinceId: 'C',
      roadId: 'r7', // Midvale (50, 50) -> Eastholm (100, 50)
      atKm: 25,
      startedAt: DateTime.utc(1914),
      nextStepAt: DateTime.utc(1914),
      dayEndsAt: DateTime.utc(1914, 1, 2),
    );
    expectPoint(battleSpot(road, map), 75, 50);
    final city = Battle(
      provinceId: 'D',
      startedAt: DateTime.utc(1914),
      nextStepAt: DateTime.utc(1914),
      dayEndsAt: DateTime.utc(1914, 1, 2),
    );
    expectPoint(battleSpot(city, map), 50, 100);
  });

  group('routeOf', () {
    /// [army] marching, with [path] still to take after its road.
    Army marching(Army army, List<String> path) =>
        army.copyWith(moving: true, path: path);

    void expectRoute(List<Point> route, List<(double, double)> expected) {
      expect(route, hasLength(expected.length));
      for (var i = 0; i < expected.length; i++) {
        expectPoint(route[i], expected[i].$1, expected[i].$2);
      }
    }

    test('halfway along r2, then r7 to Eastholm', () {
      final army = marching(armyOn('A', 'r2', 0.5), ['r7']);
      expectRoute(routeOf(army, map), [(25, 50), (50, 50), (100, 50)]);
    });

    test('on the curved r8: its position, the bend, then Eastholm', () {
      // 20 % of 82.79 km = 16.56 km along the first segment (35.36 km).
      final army = marching(armyOn('D', 'r8', 0.2), []);
      final route = routeOf(army, map);
      expect(route, hasLength(3));
      expectPoint(route[0], 50 + 35 * 16.56 / 35.36, 100 - 5 * 16.56 / 35.36);
      expectPoint(route[1], 85, 95);
      expectPoint(route[2], 100, 50);
    });

    test('with a stop: ends at it, not at the far city', () {
      // Halfway along r2, then 20 km along r7 from Midvale (50, 50).
      final onR2 = marching(armyOn('A', 'r2', 0.5), ['r7']).withStop(20);
      expectRoute(routeOf(onR2, map), [(25, 50), (50, 50), (70, 50)]);
      // Already on its last road: from its position to the stop.
      final onR7 = marching(armyOn('C', 'r7', 0.2), []).withStop(40);
      expectRoute(routeOf(onR7, map), [(60, 50), (90, 50)]);
    });

    test('with a stop past the bend of the curved r8', () {
      // r8 from Eastholm (100, 50): 60 km in, past the bend 47.43 km away.
      final army = marching(armyOn('E', 'r8', 0), []).withStop(82.79 - 60);
      final route = routeOf(army, map);
      expect(route, hasLength(3));
      expectPoint(route[1], 85, 95);
      expectPoint(route[2], 85 - 35 * 12.57 / 35.36, 95 + 5 * 12.57 / 35.36);
    });

    test('an army standing still: just its position', () {
      expectRoute(routeOf(armyOn('C', null, 0), map), [(50, 50)]);
    });
  });
}
