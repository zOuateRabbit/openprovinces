import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openprovinces/map/map_layout.dart';

void main() {
  late GameMap map;
  // The test map spans 30 km both ways; 272 = 200 px + 2 * 36 margin, so
  // this size gives 200 / 30 = 6.67 pixels per km.
  const size = Size(272, 272);
  const pxPerKm = 200 / 30;

  setUpAll(() {
    // Read the file directly: no Flutter asset loading needed.
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  MapProvince province(String id) =>
      map.provinces.firstWhere((p) => p.id == id);

  group('toScreen', () {
    test('places cities at 6.67 px per km inside the margin', () {
      final layout = MapLayout(map, size);
      expect(layout.scale, closeTo(pxPerKm, 1e-9));
      expect(layout.toScreen(province('A').city), const Offset(36, 136));
      expect(layout.toScreen(province('E').city), const Offset(236, 136));
    });

    test('a wide window does not stretch the map', () {
      final layout = MapLayout(map, const Size(472, 272));
      expect(layout.scale, closeTo(pxPerKm, 1e-9));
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

  group('roadSpotAt', () {
    test('the km along the road of the nearest point, from its A end', () {
      final layout = MapLayout(map, size); // 6.67 px per km
      final onR2 = layout.roadSpotAt(const Offset(86, 141))!; // 5 px off
      expect(onR2.road.id, 'r2');
      expect(onR2.km, closeTo(7.5, 1e-9)); // Westmark (A) at x 36
      final onR7 = layout.roadSpotAt(const Offset(206, 136))!;
      expect(onR7.road.id, 'r7');
      expect(onR7.km, closeTo(10.5, 1e-9)); // Midvale (A end) at x 136
    });

    test('on the curved r8, past its bend', () {
      // The bend (25.5, 28.5) is 10.607 km from Southfen (15, 30), r8's A
      // end; 1 km further toward Eastholm (30, 15) is (25.816, 27.551).
      final layout = MapLayout(map, size);
      final point = layout.toScreen(const Point(25.816, 27.551));
      expect(layout.roadSpotAt(point)!.km, closeTo(10.607 + 1, 0.01));
    });

    test('misses far from any road', () {
      final layout = MapLayout(map, size);
      expect(layout.roadSpotAt(const Offset(86, 156)), isNull);
    });
  });
}
