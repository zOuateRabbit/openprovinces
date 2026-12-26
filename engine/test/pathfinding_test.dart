import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  test('A to E: through Midvale', () {
    expect(findPath(map, 'A', 'E'), ['r2', 'r7']);
  });

  test('A to D: round through Midvale rather than the slow track', () {
    // r3 (the track) costs 141.4; r2 + r5 cost 100
    expect(findPath(map, 'A', 'D'), ['r2', 'r5']);
  });

  test('works in both directions', () {
    expect(findPath(map, 'E', 'A'), ['r7', 'r2']);
  });

  test('from a province to itself: empty path', () {
    expect(findPath(map, 'A', 'A'), isEmpty);
  });

  test('no road between them: null', () {
    // Two islands: X–Y and Z, with no road to Z
    final islands = GameMap(
      id: 'islands',
      name: 'Islands',
      provinces: [
        for (final id in ['X', 'Y', 'Z'])
          MapProvince(
            id: id,
            name: id,
            city: const Point(0, 0),
            terrain: Terrain.plains,
            baseRecruitment: 1,
          ),
      ],
      roads: [
        Road(
          id: 'xy',
          provinceA: 'X',
          provinceB: 'Y',
          points: const [Point(0, 0), Point(10, 0)],
        ),
      ],
    );
    expect(findPath(islands, 'X', 'Z'), isNull);
  });

  test('an unknown province is an error', () {
    expect(() => findPath(map, 'A', 'Nowhere'), throwsArgumentError);
  });

  test('an army following the path found reaches its destination', () {
    final path = findPath(map, 'A', 'E')!;
    final army = Army(
      id: 'army1',
      name: 'Test Army',
      ownerId: 'p1',
      units: {'infantry': 100},
      provinceId: 'A',
    ).startRoad(path.first, path.sublist(1));

    final arrived = advanceArmy(army, map, const Duration(days: 10)).army;
    expect(arrived.provinceId, 'E');
    expect(arrived.moving, isFalse);
  });
}
