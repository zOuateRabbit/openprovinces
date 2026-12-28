import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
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

  test('the neutral side is grey and named Neutral', () {
    expect(colorOf(state, null), neutralColor);
    expect(colorOf(state, neutralSide), neutralColor);
    expect(playerName(state, neutralSide), 'Neutral');
  });
}
