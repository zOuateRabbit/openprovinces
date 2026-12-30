import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Color;
import 'package:openprovinces/map/player_colors.dart';

void main() {
  late GameState state;

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    final map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
    state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
    );
  });

  test('players get their colour and name', () {
    expect(colorOf(state, 'p2'), playerColors[1]);
    expect(playerName(state, 'p2'), 'Eastholm');
  });

  test('a road has its holder\'s colour, softened; neutral, its own grey', () {
    const grey = Color(0xFF616161);
    expect(roadColor(state, null, grey), grey);
    final blue = roadColor(state, 'p1', grey);
    expect(blue, isNot(playerColors[0]));
    expect(blue.b, greaterThan(blue.r));
    final red = roadColor(state, 'p2', grey);
    expect(red.r, greaterThan(red.b));
  });

  test('the neutral side is grey and named Neutral', () {
    expect(colorOf(state, null), neutralColor);
    expect(colorOf(state, neutralSide), neutralColor);
    expect(playerName(state, neutralSide), 'Neutral');
  });
}
