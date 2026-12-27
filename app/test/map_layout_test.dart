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

  group('zoom and pan', () {
    // Zoom 2, shifted 100 px left and 50 px up.
    MapLayout zoomed() =>
        MapLayout(map, size, zoom: 2, pan: const Offset(-100, -50));

    test('moves cities: base position × zoom + pan', () {
      // Midvale: (136, 136) at zoom 1 -> (272 - 100, 272 - 50).
      expect(zoomed().toScreen(province('C').city), const Offset(172, 222));
    });

    test('symbols grow by √zoom, and hit testing follows', () {
      final layout = zoomed();
      expect(layout.radiusOf(province('C')), closeTo(15.56, 0.01)); // 11 × √2
      // 14 px from the centre: inside at zoom 2, outside at zoom 1.
      expect(layout.provinceAt(const Offset(186, 222))?.id, 'C');
      expect(MapLayout(map, size).provinceAt(const Offset(150, 136)), isNull);
    });
  });

  group('armyAt', () {
    Army armyIn(String provinceId, {String id = 'a', String owner = 'p1'}) =>
        Army(
          id: id,
          name: 'Test Army',
          ownerId: owner,
          units: {'infantry': 10},
          provinceId: provinceId,
        );

    test("finds a counter at the top right of its city's circle", () {
      final layout = MapLayout(map, size);
      // Westmark (36, 136), capital radius 14: counter at (50, 122).
      expect(layout.armyAt(const Offset(50, 122), [armyIn('A')])?.id, 'a');
    });

    test("misses at the city's centre, 19.8 px from the counter", () {
      final layout = MapLayout(map, size);
      expect(layout.armyAt(const Offset(36, 136), [armyIn('A')]), isNull);
    });

    test('armies in one city are stacked upwards, each one found', () {
      final layout = MapLayout(map, size);
      final armies = [
        armyIn('A'),
        armyIn('A', id: 'b', owner: 'p2'),
        armyIn('C', id: 'c'), // another city: not in the stack
      ];
      // The second counter one step (16 px at zoom 1) above the first.
      expect(layout.armyCenter(armies[1], armies), const Offset(50, 106));
      expect(layout.armyAt(const Offset(50, 122), armies)?.id, 'a');
      expect(layout.armyAt(const Offset(50, 106), armies)?.id, 'b');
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
