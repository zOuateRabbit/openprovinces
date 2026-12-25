import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openprovinces/map/map_layout.dart';

void main() {
  late GameMap map;
  // The test map spans 100 km both ways; 272 = 100 km * 2 + 2 * 36 margin,
  // so this size gives exactly 2 pixels per km.
  const size = Size(272, 272);

  setUpAll(() {
    // Read the file directly: no Flutter asset loading needed.
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  MapProvince province(String id) =>
      map.provinces.firstWhere((p) => p.id == id);

  group('toScreen', () {
    test('places cities at 2 px per km inside the margin', () {
      final layout = MapLayout(map, size);
      expect(layout.scale, 2);
      expect(layout.toScreen(province('A').city), const Offset(36, 136));
      expect(layout.toScreen(province('E').city), const Offset(236, 136));
    });

    test('a wide window does not stretch the map', () {
      final layout = MapLayout(map, const Size(472, 272));
      expect(layout.scale, 2);
    });
  });

  group('provinceAt', () {
    test('finds a city at its centre and inside its circle', () {
      final layout = MapLayout(map, size);
      expect(layout.provinceAt(const Offset(136, 136))?.id, 'C');
      expect(layout.provinceAt(const Offset(146, 136))?.id, 'C'); // 10 px
    });

    test('misses just outside the circle', () {
      final layout = MapLayout(map, size);
      expect(layout.provinceAt(const Offset(149, 136)), isNull); // 13 px
    });

    test('a capital has a bigger circle', () {
      final layout = MapLayout(map, size);
      expect(layout.provinceAt(const Offset(49, 136))?.id, 'A'); // 13 px
    });
  });

  group('roadAt', () {
    test('finds a road on it and near it', () {
      final layout = MapLayout(map, size);
      expect(layout.roadAt(const Offset(86, 136))?.id, 'r2'); // middle
      expect(layout.roadAt(const Offset(86, 141))?.id, 'r2'); // 5 px off
    });

    test('misses far from any road', () {
      final layout = MapLayout(map, size);
      expect(layout.roadAt(const Offset(86, 156)), isNull); // 20 px off
    });
  });
}
