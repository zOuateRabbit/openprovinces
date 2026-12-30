import 'dart:convert';

import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();
  final r4 = roadOf(map, 'r4'); // Northwood (B) to Midvale (C), 15 km
  const day = Duration(days: 1);

  /// A new game without armies: Westmark (p1) owns A and [west], Eastholm
  /// (p2) owns E and [east], the rest is neutral.
  GameState game({
    List<String> west = const ['B'],
    List<String> east = const ['D'],
    Map<String, List<RoadStretch>> roads = const {},
  }) => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    extraOwners: {for (final p in west) p: 'p1', for (final p in east) p: 'p2'},
  ).copyWith(armies: const [], roads: roads);

  /// Checks that [road] of [state] is held as [expected], from its
  /// provinceA end: each owner, and the km where their stretch ends.
  void expectHeld(
    GameState state,
    List<(String?, double)> expected, {
    String road = 'r4',
  }) {
    final held = stretchesOf(state, roadOf(map, road));
    expect([for (final s in held) s.ownerId], [for (final e in expected) e.$1]);
    for (final (i, s) in held.indexed) {
      expect(s.toKm, closeTo(expected[i].$2, 1e-6));
    }
  }

  test('at the start: whole between one owner\'s cities, else half each', () {
    expectHeld(game(west: ['B', 'C']), [('p1', 15)]);
    expectHeld(game(east: ['C']), [('p1', 7.5), ('p2', 15)]);
    expectHeld(game(), [('p1', 7.5), (null, 15)]); // C is neutral
  });

  test('who holds a road at a spot', () {
    final state = game(east: ['C']);
    expect(roadOwnerAt(state, r4, 0), 'p1');
    expect(roadOwnerAt(state, r4, 7), 'p1');
    expect(roadOwnerAt(state, r4, 8), 'p2');
    expect(roadOwnerAt(state, r4, 15), 'p2');
  });

  test('a balanced road stays as it is', () {
    final state = withRoadControl(game(east: ['C']), map);
    expect(spreadRoadControl(state, map, day), same(state));
  });

  test('a captured city takes its road back to the middle, 5 km a day', () {
    // Eastholm has just taken Midvale: the road is still all Westmark's.
    final taken = game(
      east: ['C'],
      roads: {
        'r4': const [RoadStretch('p1', 15)],
      },
    );
    expectHeld(spreadRoadControl(taken, map, day), [('p1', 10), ('p2', 15)]);
    // Up to the middle, no further.
    expectHeld(spreadRoadControl(taken, map, day * 5), [
      ('p1', 7.5),
      ('p2', 15),
    ]);
  });

  test('between two cities of one owner, it becomes all theirs', () {
    // Westmark has just taken Midvale: it spreads from both ends.
    final taken = game(
      west: ['B', 'C'],
      roads: {
        'r4': const [RoadStretch('p1', 5), RoadStretch('p2', 15)],
      },
    );
    expectHeld(spreadRoadControl(taken, map, day ~/ 2), [
      ('p1', 7.5),
      ('p2', 12.5),
      ('p1', 15),
    ]);
    expectHeld(spreadRoadControl(taken, map, day), [('p1', 15)]);
  });

  test('a third owner takes over what the last one held', () {
    // Eastholm held Midvale, which is neutral now.
    final state = game(
      roads: {
        'r4': const [RoadStretch('p1', 7.5), RoadStretch('p2', 15)],
      },
    );
    expectHeld(spreadRoadControl(state, map, day), [
      ('p1', 7.5),
      ('p2', 10),
      (null, 15),
    ]);
    expectHeld(spreadRoadControl(state, map, day * 2), [
      ('p1', 7.5),
      (null, 15),
    ]);
  });

  test('many short steps end like a long one', () {
    final taken = game(
      east: ['C'],
      roads: {
        'r4': const [RoadStretch('p1', 15)],
      },
    );
    var state = taken;
    for (var minute = 0; minute < 24 * 60; minute++) {
      state = spreadRoadControl(state, map, const Duration(minutes: 1));
    }
    expectHeld(state, [('p1', 10), ('p2', 15)]);
  });

  test(
    'advance: an army takes a city, whose roads follow little by little',
    () {
      // Westmark's army is an hour from Midvale, neutral and undefended.
      final state = game().copyWith(
        armies: [
          Army(
            id: 'w',
            name: '1st Army',
            ownerId: 'p1',
            units: const {'infantry': 10000},
            provinceId: 'B',
            roadId: 'r4',
            progress: 1 - 25 / 24 / 15,
            moving: true,
          ),
        ],
      );
      final hours = advance(state, map, const Duration(hours: 6));
      expect(hours.provinces['C']!.ownerId, 'p1');
      final held = stretchesOf(hours, r4);
      // Not all at once: a neutral stretch is left in between.
      expect([for (final s in held) s.ownerId], ['p1', null, 'p1']);
      expectHeld(advance(hours, map, day), [('p1', 15)]);
    },
  );

  group('armies', () {
    /// An army of [ownerId]'s on r4 at [km] from Northwood (B), marching
    /// to Midvale (C) if [moving], or from there if it came [fromC].
    Army onR4(
      String ownerId,
      double km, {
      bool moving = false,
      bool fromC = false,
      double morale = 100,
      int men = 10000,
    }) => Army(
      id: ownerId,
      name: 'Army of $ownerId',
      ownerId: ownerId,
      units: {'infantry': men},
      provinceId: fromC ? 'C' : 'B',
      roadId: 'r4',
      progress: fromC ? 1 - km / 15 : km / 15,
      moving: moving,
      morale: morale,
    );

    /// Westmark holds Northwood, Eastholm Midvale: r4 is split at 7.5 km.
    GameState split(List<Army> armies, {double at = 7.5}) => game(east: ['C'])
        .copyWith(
          armies: armies,
          roads: {
            'r4': [RoadStretch('p1', at), const RoadStretch('p2', 15)],
          },
        );

    test('marching on, the road is theirs right behind them', () {
      // 6 hours at 20 km a day: 5 km into Eastholm's half.
      final state = advance(
        split([onR4('p1', 7.5, moving: true)]),
        map,
        const Duration(hours: 6),
      );
      expect(state.armies.single.progress * 15, closeTo(12.5, 1e-6));
      expectHeld(state, [('p1', 12.5), ('p2', 15)]);
    });

    test('from the other end too', () {
      final state = advance(
        split([onR4('p2', 7.5, moving: true, fromC: true)]),
        map,
        const Duration(hours: 6),
      );
      expectHeld(state, [('p1', 2.5), ('p2', 15)]);
    });

    test('standing, they hold the line', () {
      final state = split([onR4('p1', 12)], at: 12);
      expectHeld(advance(state, map, day * 3), [('p1', 12), ('p2', 15)]);
    });

    test('once they are gone, it drifts back to the middle', () {
      final state = split(const [], at: 12);
      expectHeld(advance(state, map, day ~/ 2), [('p1', 9.5), ('p2', 15)]);
      expectHeld(advance(state, map, day * 3), [('p1', 7.5), ('p2', 15)]);
    });

    test('cut off: the road behind them is lost, up to them', () {
      // Northwood is Eastholm's now, behind Westmark's army at 10 km.
      final state = game(west: [], east: ['B', 'C']).copyWith(
        armies: [onR4('p1', 10)],
        roads: {
          'r4': const [RoadStretch('p1', 10), RoadStretch('p2', 15)],
        },
      );
      expectHeld(spreadRoadControl(state, map, day), [
        ('p2', 5),
        ('p1', 10),
        ('p2', 15),
      ]);
    });

    test('broken, they neither take the road nor hold it', () {
      final fleeing = split([onR4('p1', 7.5, moving: true, morale: 10)]);
      expectHeld(advance(fleeing, map, const Duration(hours: 8)), [
        ('p1', 7.5),
        ('p2', 15),
      ]);
      final standing = split([onR4('p1', 12, morale: 10)], at: 12);
      expectHeld(spreadRoadControl(standing, map, day), [
        ('p1', 7.5),
        ('p2', 15),
      ]);
    });

    test('halted by a defended city, only the road up to it', () {
      // Eastholm's army stands in Midvale; Westmark's marches on through.
      final state = split([
        onR4('p1', 14.9, moving: true).copyWith(path: ['r7']),
        onR4('p2', 0).enterCity('C'),
      ], at: 14.9);
      final after = advance(state, map, const Duration(hours: 1));
      expect(after.armies.first.provinceId, 'C'); // fighting there
      expectHeld(after, [('p1', 15)]);
      expectHeld(after, [('p2', 15)], road: 'r7');
    });

    test('in a road battle the line is at the battle\'s spot', () {
      var state = split([
        onR4('p1', 4, moving: true),
        onR4('p2', 14, moving: true, fromC: true),
      ]);
      state = advance(state, map, const Duration(hours: 8));
      final spot = state.battles.single.atKm;
      expectHeld(state, [('p1', spot), ('p2', 15)]);
      // It stays there while they fight, even off the middle.
      state = advance(state, map, const Duration(hours: 3));
      expect(state.battles, hasLength(1));
      expectHeld(state, [('p1', spot), ('p2', 15)]);
    });

    test('one long advance gives the same as hour by hour', () {
      final start = split([onR4('p1', 2, moving: true)]);
      var hourly = start;
      for (var h = 0; h < 12; h++) {
        hourly = advance(hourly, map, const Duration(hours: 1));
      }
      final once = advance(start, map, const Duration(hours: 12));
      expectHeld(once, [
        for (final s in stretchesOf(hourly, r4)) (s.ownerId, s.toKm),
      ]);
    });
  });

  test('saved and read back; a save without it starts evenly', () {
    final state = advance(game(east: ['C']), map, day);
    final json =
        jsonDecode(jsonEncode(gameStateToJson(state))) as Map<String, dynamic>;
    expect(gameStateFromJson(json).roads, state.roads);
    json.remove('roads');
    final old = gameStateFromJson(json);
    expect(old.roads, isEmpty);
    expectHeld(old, [('p1', 7.5), ('p2', 15)]);
    expect(advance(old, map, day).roads.keys, map.roads.map((r) => r.id));
  });
}
