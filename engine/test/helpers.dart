import 'dart:convert';

import 'package:engine/engine.dart';

// The tests also run as JavaScript (the web app's engine): there, Node
// reads the files.
import 'read_file_node.dart' if (dart.library.io) 'read_file_io.dart';

/// The 5-province test map (test/data/test_map.json). Tests run from the
/// package folder (engine/), so the path is relative to it.
GameMap loadTestMap() {
  final json = jsonDecode(readFile('test/data/test_map.json'));
  return GameMap.fromJson(json as Map<String, dynamic>);
}

/// A road of [map] by id.
Road roadOf(GameMap map, String id) => map.roads.firstWhere((r) => r.id == id);
