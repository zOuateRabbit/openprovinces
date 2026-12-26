import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();
  final r2 = roadOf(map, 'r2'); // A–C, 50 km, quality 1.0
  final r3 = roadOf(map, 'r3'); // A–D, 70.7 km, quality 0.5 (a track)

  /// An infantry army leaving Westmark (A) on [road], with [path] after it.
  Army marching(
    Road road, {
    Map<String, int> units = const {'infantry': 100},
    List<String> path = const [],
  }) => Army(
    id: 'army1',
    name: 'Test Army',
    ownerId: 'p1',
    units: units,
    provinceId: 'A',
    roadId: road.id,
    path: path,
    moving: true,
  );

  group('armySpeed', () {
    test('infantry marches at 25 km/day', () {
      expect(armySpeed(marching(r2)), 25);
    });

    test('an army goes at the speed of its slowest unit type', () {
      const speeds = {'infantry': 25.0, 'artillery': 10.0, 'cavalry': 50.0};
      final mixed = marching(
        r2,
        units: {'infantry': 100, 'artillery': 5, 'cavalry': 20},
      );
      expect(armySpeed(mixed, speeds), 10);
    });

    test('a unit type with no troops left does not slow the army', () {
      const speeds = {'infantry': 25.0, 'artillery': 10.0};
      final noGuns = marching(r2, units: {'infantry': 100, 'artillery': 0});
      expect(armySpeed(noGuns, speeds), 25);
    });
  });

  group('advanceArmy on one road', () {
    test('one day on a 50 km road: halfway', () {
      final moved = advanceArmy(
        marching(r2),
        map,
        const Duration(days: 1),
      ).army;
      expect(moved.progress, 0.5);
      expect(moved.roadId, 'r2');
      expect(moved.moving, isTrue);
    });

    test('a track (quality 0.5) is slower', () {
      final moved = advanceArmy(
        marching(r3),
        map,
        const Duration(days: 1),
      ).army;
      // 25 km/day × 0.5 = 12.5 km out of 70.7 km
      expect(moved.progress, closeTo(0.177, 0.001));
    });

    test('a stopped army does not move', () {
      final stopped = marching(r2).copyWith(moving: false);
      final after = advanceArmy(stopped, map, const Duration(days: 1)).army;
      expect(after.progress, 0);
    });

    test('returns a new army and leaves the original unchanged', () {
      final before = marching(r2);
      advanceArmy(before, map, const Duration(days: 1));
      expect(before.progress, 0);
    });
  });

  group('advanceArmy arriving', () {
    test('reaching the end of the road: stops in the city', () {
      // r2 is 50 km: exactly 2 days at 25 km/day
      final moved = advanceArmy(
        marching(r2),
        map,
        const Duration(days: 2),
      ).army;
      expect(moved.provinceId, 'C');
      expect(moved.roadId, isNull);
      expect(moved.progress, 0);
      expect(moved.moving, isFalse);
    });

    test('leftover time is used on the next road of the path', () {
      // A→C on r2 (2 days), then C→E on r7: 1 day = 25 of its 50 km
      final army = marching(r2, path: ['r7']);
      final moved = advanceArmy(army, map, const Duration(days: 3)).army;
      expect(moved.provinceId, 'C');
      expect(moved.roadId, 'r7');
      expect(moved.progress, 0.5);
      expect(moved.path, isEmpty);
      expect(moved.moving, isTrue);
    });

    test('at the end of the path: stops in the last city', () {
      final army = marching(r2, path: ['r7']);
      final moved = advanceArmy(army, map, const Duration(days: 10)).army;
      expect(moved.provinceId, 'E');
      expect(moved.roadId, isNull);
      expect(moved.moving, isFalse);
    });

    test('reports the cities entered on the way, in order', () {
      final army = marching(r2, path: ['r7']);
      final result = advanceArmy(army, map, const Duration(days: 10));
      expect(result.entered, ['C', 'E']);
    });

    test('a path road that does not start at the city reached is an error', () {
      // After r2 the army is in C, but r6 goes from B to E
      final army = marching(r2, path: ['r6']);
      expect(
        () => advanceArmy(army, map, const Duration(days: 3)),
        throwsStateError,
      );
    });
  });
}
