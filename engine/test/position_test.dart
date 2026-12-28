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
    expectPoint(positionOf(armyOn('C', null, 0), map), 15, 15);
  });

  test('halfway along a straight road', () {
    // r2: Westmark (0, 15) -> Midvale (15, 15).
    expectPoint(positionOf(armyOn('A', 'r2', 0.5), map), 7.5, 15);
  });

  test('a road taken from its other end is walked backwards', () {
    // r2 from Midvale: a quarter of 15 km towards Westmark.
    expectPoint(positionOf(armyOn('C', 'r2', 0.25), map), 11.25, 15);
  });

  test('on a curved road, past the bend', () {
    // r8: Southfen (15, 30) -> bend (25.5, 28.5) -> Eastholm (30, 15).
    // Half of 24.837 km is 12.418 km: 1.812 km into the second segment.
    expectPoint(positionOf(armyOn('D', 'r8', 0.5), map), 26.07, 26.78);
  });

  test('battleSpot: a road battle at its km, a city battle at the city', () {
    final road = Battle(
      id: 'road:x',
      provinceId: 'C',
      roadId: 'r7', // Midvale (15, 15) -> Eastholm (30, 15)
      atKm: 7.5,
      startedAt: DateTime.utc(1914),
      nextStepAt: DateTime.utc(1914),
      dayEndsAt: DateTime.utc(1914, 1, 2),
    );
    expectPoint(battleSpot(road, map), 22.5, 15);
    final city = Battle(
      provinceId: 'D',
      startedAt: DateTime.utc(1914),
      nextStepAt: DateTime.utc(1914),
      dayEndsAt: DateTime.utc(1914, 1, 2),
    );
    expectPoint(battleSpot(city, map), 15, 30);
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
      expectRoute(routeOf(army, map), [(7.5, 15), (15, 15), (30, 15)]);
    });

    test('on the curved r8: its position, the bend, then Eastholm', () {
      // 20 % of 24.837 km = 4.967 km along the first segment (10.607 km).
      final army = marching(armyOn('D', 'r8', 0.2), []);
      final route = routeOf(army, map);
      expect(route, hasLength(3));
      expectPoint(
        route[0],
        15 + 10.5 * 4.967 / 10.607,
        30 - 1.5 * 4.967 / 10.607,
      );
      expectPoint(route[1], 25.5, 28.5);
      expectPoint(route[2], 30, 15);
    });

    test('with a stop: ends at it, not at the far city', () {
      // Halfway along r2, then 6 km along r7 from Midvale (15, 15).
      final onR2 = marching(armyOn('A', 'r2', 0.5), ['r7']).withStop(6);
      expectRoute(routeOf(onR2, map), [(7.5, 15), (15, 15), (21, 15)]);
      // Already on its last road: from its position to the stop.
      final onR7 = marching(armyOn('C', 'r7', 0.2), []).withStop(12);
      expectRoute(routeOf(onR7, map), [(18, 15), (27, 15)]);
    });

    test('with a stop past the bend of the curved r8', () {
      // r8 from Eastholm (30, 15): 18 km in, past the bend 14.230 km away.
      final army = marching(armyOn('E', 'r8', 0), []).withStop(24.837 - 18);
      final route = routeOf(army, map);
      expect(route, hasLength(3));
      expectPoint(route[1], 25.5, 28.5);
      expectPoint(
        route[2],
        25.5 - 10.5 * 3.770 / 10.607,
        28.5 + 1.5 * 3.770 / 10.607,
      );
    });

    test('an army standing still: just its position', () {
      expectRoute(routeOf(armyOn('C', null, 0), map), [(15, 15)]);
    });
  });
}
