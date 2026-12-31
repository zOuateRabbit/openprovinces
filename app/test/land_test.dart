import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openprovinces/map/contours.dart';
import 'package:openprovinces/map/land.dart';
import 'package:openprovinces/map/map_layout.dart';

void main() {
  final map = GameMap.fromJson(
    jsonDecode(File('assets/maps/test_map.json').readAsStringSync())
        as Map<String, dynamic>,
  );

  test('the land is as high as the cities, and close to it on the roads', () {
    final land = Land(map);
    for (final p in map.provinces) {
      expect(land.at(p.city.x, p.city.y), closeTo(p.height, 0.5));
    }
    for (final r in map.roads) {
      for (var km = 0.0; km < r.length; km += 0.5) {
        final at = pointOnRoad(r, r.provinceA, km);
        expect(land.at(at.x, at.y), closeTo(heightAt(r, km), 20));
      }
    }
  });

  test('a map with its cities in a line, or a single one', () {
    MapProvince city(String id, double x, double height) => MapProvince(
      id: id,
      name: id,
      city: Point(x, 0),
      terrain: Terrain.plains,
      baseRecruitment: 0,
      height: height,
    );
    for (final cities in [
      [city('a', 0, 100)],
      [city('a', 0, 100), city('b', 10, 300)],
    ]) {
      final land = Land(
        GameMap(id: 'x', name: 'x', provinces: cities, roads: const []),
      );
      for (final p in cities) {
        expect(land.at(p.city.x, 0), closeTo(p.height, 0.5));
      }
    }
  });

  test('contours: one line each time the land climbs by [between]', () {
    // A slope of 1 per unit, 10 wide and 1 deep: lines at 2, 4, 6 and 8.
    final lines = contoursOf(
      const Rect.fromLTWH(0.5, 0, 9, 1),
      (x, y) => x,
      step: 1,
      between: 2,
    );
    expect([for (var i = 0; i < 12; i += 4) lines.others[i]], [2, 4, 6]);
    expect(lines.others, hasLength(12));
    expect(lines.main.first, 8); // every fourth
  });

  test('toKm undoes toScreen, at any zoom', () {
    final layout = MapLayout(
      map,
      const Size(800, 600),
      zoom: 3,
      pan: const Offset(-120, -40),
    );
    final back = layout.toKm(layout.toScreen(const Point(12, 7)));
    expect(back.x, closeTo(12, 1e-9));
    expect(back.y, closeTo(7, 1e-9));
  });
}
