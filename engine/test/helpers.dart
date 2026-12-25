import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';

/// The 5-province test map (test/data/test_map.json). Tests run from the
/// package folder (engine/), so the path is relative to it.
GameMap loadTestMap() {
  final json = jsonDecode(File('test/data/test_map.json').readAsStringSync());
  return GameMap.fromJson(json as Map<String, dynamic>);
}

/// A road of [map] by id.
Road roadOf(GameMap map, String id) => map.roads.firstWhere((r) => r.id == id);
