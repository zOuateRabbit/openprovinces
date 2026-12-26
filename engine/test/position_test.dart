import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  Army armyOn(String from, String? roadId, double progress) => Army(
    id: 'a',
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
}
