import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openprovinces/game/resource_bar.dart';

void main() {
  late GameMap map;

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  test('formatAmount and formatChange: short, with a sign', () {
    expect(formatAmount(59400), '59.4k');
    expect(formatAmount(850.9), '850'); // what is really in stock
    expect(formatChange(9800), '+9.8k');
    expect(formatChange(-1200), '-1.2k');
    expect(formatChange(0), '+0');
  });

  test('netPerDay: production, minus what the armies eat (food)', () {
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
    );
    // Westmark's capital: 18k food, 6k materials, 9k money; its 10k army
    // eats 10k food.
    expect(netPerDay(state, map, 'p1'), {
      Resource.money: 9000,
      Resource.food: 8000,
      Resource.materials: 6000,
    });
  });
}
