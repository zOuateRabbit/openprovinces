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

/// Every road of [map] held whole by [playerId], for tests about marching
/// at full speed.
Map<String, List<RoadStretch>> roadsHeldBy(String playerId, GameMap map) => {
  for (final r in map.roads) r.id: [RoadStretch(playerId, r.length)],
};

/// A match on [map] where Westmark (p1) holds every province and road.
GameState allWestmark(GameMap map) => newGame(
  map: map,
  players: const [Player(id: 'p1', name: 'Westmark', capitalId: 'A')],
  start: DateTime.utc(1914, 6, 1),
  extraOwners: {for (final p in map.provinces) p.id: 'p1'},
);

/// A road of [map] by id.
Road roadOf(GameMap map, String id) => map.roads.firstWhere((r) => r.id == id);
