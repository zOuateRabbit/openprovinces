import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:test/test.dart';

void main() {
  // Tests run from the package folder (engine/), so this path is relative
  // to it.
  final json = jsonDecode(File('test/data/test_map.json').readAsStringSync());
  final map = GameMap.fromJson(json as Map<String, dynamic>);

  Road road(String id) => map.roads.firstWhere((r) => r.id == id);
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
    expect(westmark.baseProduction, 5);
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
}
