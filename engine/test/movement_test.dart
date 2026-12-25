import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();
  final r2 = roadOf(map, 'r2'); // A–C, 50 km, quality 1.0
  final r3 = roadOf(map, 'r3'); // A–D, 70.7 km, quality 0.5 (a track)

  /// An infantry army leaving Westmark (A) on [road].
  Army marching(
    Road road, {
    Map<String, int> units = const {'infantry': 100},
  }) => Army(
    id: 'army1',
    ownerId: 'p1',
    units: units,
    provinceId: 'A',
    roadId: road.id,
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

  group('advanceOnRoad', () {
    test('one day on a 50 km road: halfway', () {
      final moved = advanceOnRoad(marching(r2), r2, const Duration(days: 1));
      expect(moved.progress, 0.5);
    });

    test('a track (quality 0.5) is slower', () {
      final moved = advanceOnRoad(marching(r3), r3, const Duration(days: 1));
      // 25 km/day × 0.5 = 12.5 km out of 70.7 km
      expect(moved.progress, closeTo(0.177, 0.001));
    });

    test('stops at the end of the road', () {
      final moved = advanceOnRoad(marching(r2), r2, const Duration(days: 5));
      expect(moved.progress, 1.0);
    });

    test('a stopped army does not move', () {
      final stopped = marching(r2).copyWith(moving: false);
      final after = advanceOnRoad(stopped, r2, const Duration(days: 1));
      expect(after.progress, 0);
    });

    test('returns a new army and leaves the original unchanged', () {
      final before = marching(r2);
      advanceOnRoad(before, r2, const Duration(days: 1));
      expect(before.progress, 0);
    });
  });
}
