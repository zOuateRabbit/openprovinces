import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:openprovinces/map/map_painter.dart';

void main() {
  late GameMap map;
  late GameState state;

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
    state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
      extraOwners: {'B': 'p1'},
    );
  });

  test('a capital shows its recruitment office', () {
    final icons = cityIcons(state, 'A', playerId: 'p1');
    expect([for (final i in icons) i.icon], [Icons.badge]);
    expect(icons.single.damaged, isFalse);
  });

  test('a construction shows a hammer after the buildings', () {
    final next = orderBuild(state, 'p1', 'A', Building.farm);
    expect(
      [for (final i in cityIcons(next, 'A', playerId: 'p1')) i.icon],
      [Icons.badge, Icons.construction],
    );
  });

  test('a captured city shows a damaged office', () {
    final taken = state.copyWith(
      provinces: {
        ...state.provinces,
        'A': state.provinces['A']!.takenBy(
          ownerId: 'p2',
          previousOwnerId: 'p1',
          morale: 40,
        ),
      },
    );
    final office = cityIcons(taken, 'A').first;
    expect(office.icon, Icons.badge);
    expect(office.damaged, isTrue);
  });
}
