import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openprovinces/map/fire_floats.dart';
import 'package:openprovinces/map/player_colors.dart' show colorOf;

void main() {
  late GameMap map;
  late GameState start;

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
    start = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
      cityGarrison: 1000,
      startingGuns: 5,
    );
  });

  /// Westmark's 1st Army shelling Midvale's garrison, [lost] men killed so
  /// far; [startedAt] 0 or 1 hour after the start (a new barrage).
  GameState shelling(int lost, {int startedAt = 0}) {
    final t = start.gameTime.add(Duration(hours: startedAt));
    return start.copyWith(
      barrages: [
        Barrage(
          armyId: start.armies[0].id,
          ownerId: 'p1',
          armyName: start.armies[0].name,
          targetArmyId: null,
          provinceId: 'C',
          targetOwnerId: '',
          startedAt: t,
          stepStartedAt: t,
          km: 6,
          loss: 10,
          lost: lost,
        ),
      ],
    );
  }

  Duration ms(int n) => Duration(milliseconds: n);

  test('the first dead show at once, at the target', () {
    final floats = FireFloats()..tick(shelling(0), map, ms(0));
    expect(floats.visible, isEmpty); // nothing killed yet
    floats.tick(shelling(30), map, ms(100));
    final f = floats.visible.single;
    expect(f.men, 30);
    expect(f.at, map.province('C').city);
    expect(f.t, 0);
  });

  test('then summed, once a second', () {
    final floats = FireFloats()
      ..tick(shelling(0), map, ms(0))
      ..tick(shelling(30), map, ms(100)) // shown: 30
      ..tick(shelling(50), map, ms(500))
      ..tick(shelling(80), map, ms(900));
    expect(floats.visible.map((f) => f.men), [30]); // 50 waiting
    floats.tick(shelling(90), map, ms(1100));
    expect(floats.visible.map((f) => f.men), [30, 60]);
  });

  test('a number rises for 1.5 s, then is gone', () {
    final floats = FireFloats()
      ..tick(shelling(0), map, ms(0))
      ..tick(shelling(30), map, ms(0))
      ..tick(shelling(30), map, ms(750));
    expect(floats.visible.single.t, 0.5);
    floats.tick(shelling(30), map, ms(1500));
    expect(floats.visible, isEmpty);
    expect(floats.isNotEmpty, isFalse);
  });

  test("a battle: each side's dead, in its colour, side by side", () {
    // Both 1st Armies in Midvale (no garrison there): a battle.
    var state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
    );
    state = state.copyWith(
      armies: [for (final a in state.armies) a.enterCity('C')],
    );
    state = advance(state, map, Duration.zero); // the battle starts
    final floats = FireFloats()..tick(state, map, ms(0));
    expect(floats.visible, isEmpty); // nobody fell yet

    state = advance(state, map, const Duration(hours: 3));
    floats.tick(state, map, ms(100));
    final lost = state.battles.single.lossesTotal;
    final shown = {for (final f in floats.visible) f.halo: f};
    expect(shown.keys, {colorOf(state, 'p1'), colorOf(state, 'p2')});
    for (final p in ['p1', 'p2']) {
      final f = shown[colorOf(state, p)]!;
      expect(f.men, lost[p]);
      expect(f.at, map.province('C').city);
    }
    expect({for (final f in floats.visible) f.dx}, {-0.5, 0.5});
  });

  test('a new barrage counts from its own start', () {
    final floats = FireFloats()
      ..tick(shelling(500), map, ms(0)) // first seen: all 500 shown
      ..tick(shelling(20, startedAt: 1), map, ms(2000));
    expect(floats.visible.single.men, 20); // not 20 − 500
  });
}
