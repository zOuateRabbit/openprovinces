import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  Road road(String id) => roadOf(map, id);
  MapProvince province(String id) =>
      map.provinces.firstWhere((p) => p.id == id);

  test('loads every province and road', () {
    expect(map.id, 'test-5');
    expect(map.provinces, hasLength(5));
    expect(map.roads, hasLength(8));
  });

  test('reads province fields, with defaults', () {
    final westmark = province('A');
    expect(westmark.name, 'Westmark');
    expect(westmark.city.x, 0);
    expect(westmark.city.y, 50);
    expect(westmark.terrain, Terrain.plains);
    expect(westmark.baseRecruitment, 500);
    expect(westmark.isCapital, isTrue);

    expect(province('B').isCapital, isFalse); // missing in the file
  });

  test('reads road fields, with defaults', () {
    expect(road('r1').provinceA, 'A');
    expect(road('r1').provinceB, 'B');
    expect(road('r3').quality, 0.5);
    expect(road('r2').quality, 1.0); // missing in the file
    expect(road('r8').points, hasLength(3)); // the curved road
  });

  test('finds a province by id', () {
    expect(map.province('C').name, 'Midvale');
    expect(() => map.province('Z'), throwsArgumentError);
  });

  test('computes road lengths from their points', () {
    expect(road('r2').length, 50); // straight, horizontal
    // straight, diagonal: √5000
    expect(road('r1').length, closeTo(70.71, 0.01));
    expect(road('r8').length, closeTo(82.79, 0.01)); // curved: √1250 + √2250
  });
}
