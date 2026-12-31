import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();
  final home = allWestmark(map); // at full speed everywhere

  /// An infantry army of [playerId]'s, in Westmark (A).
  Army army(String playerId) => Army(
    id: 'army1',
    name: 'Test Army',
    ownerId: playerId,
    units: const {'infantry': 100},
    provinceId: 'A',
  );

  test('D to E: through Midvale when the direct road is held by others', () {
    // The direct road: 24.8 km at 80%, like 31 km. Through Midvale: 30 km.
    final state = home.copyWith(
      roads: {
        ...roadsHeldBy('p1', map),
        'r8': [RoadStretch('p2', map.road('r8').length)],
      },
    );
    expect(findPath(state, map, army('p1'), 'D', 'E')?.path, ['r5', 'r7']);
    expect(findPath(state, map, army('p2'), 'D', 'E')?.path, ['r8']);
  });

  test('A to E: through Midvale', () {
    expect(findPath(home, map, army('p1'), 'A', 'E')?.path, ['r2', 'r7']);
  });

  test('A to D: round through Midvale rather than the slow track', () {
    // r3 (the track) costs 141.4; r2 + r5 cost 100
    expect(findPath(home, map, army('p1'), 'A', 'D')?.path, ['r2', 'r5']);
  });

  test('works in both directions', () {
    expect(findPath(home, map, army('p1'), 'E', 'A')?.path, ['r7', 'r2']);
  });

  test('from a province to itself: empty path', () {
    expect(findPath(home, map, army('p1'), 'A', 'A')?.path, isEmpty);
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
    final state = newGame(
      map: islands,
      players: const [Player(id: 'p1', name: 'X', capitalId: 'X')],
      start: DateTime.utc(1914, 6, 1),
    );
    expect(findPath(state, islands, army('p1'), 'X', 'Z')?.path, isNull);
  });

  test('an unknown province is an error', () {
    expect(
      () => findPath(home, map, army('p1'), 'A', 'Nowhere')?.path,
      throwsArgumentError,
    );
  });

  test('an army following the path found reaches its destination', () {
    final path = findPath(home, map, army('p1'), 'A', 'E')!.path;
    final sent = army('p1').startRoad(path.first, path.sublist(1));

    final arrived = advanceArmy(sent, home, map, const Duration(days: 10)).army;
    expect(arrived.provinceId, 'E');
    expect(arrived.moving, isFalse);
  });
}
