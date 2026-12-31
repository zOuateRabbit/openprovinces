import 'dart:convert';

import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  Army at(
    String id,
    String city,
    int men, {
    String owner = 'p1',
    double morale = 100,
  }) => Army(
    id: id,
    name: 'Army $id',
    ownerId: owner,
    units: {'infantry': men},
    provinceId: city,
    morale: morale,
  );

  /// Westmark holding everything, without garrisons, with only [armies].
  GameState game(List<Army> armies) {
    final state = allWestmark(map);
    return state.copyWith(
      armies: armies,
      provinces: {
        for (final MapEntry(:key, :value) in state.provinces.entries)
          key: value.copyWith(garrison: const {}, recruitmentPaused: true),
      },
    );
  }

  GameState hours(GameState state, int n) {
    var next = state;
    for (var h = 0; h < n; h++) {
      next = advance(next, map, const Duration(hours: 1));
    }
    return next;
  }

  int men(Army a) => troopCount(a.units);

  // To Midvale (C): 15 km from Westmark (A), Northwood (B), Southfen (D) and
  // Eastholm (E), 14h24 at 25 km a day.
  test('they march to a city and merge as they arrive', () {
    final start = game([
      at('a', 'A', 1000),
      at('b', 'B', 3000),
      at('c', 'C', 2000), // already there: it waits
    ]);
    // b sets off later: it is stopped a while on its way.
    var state = orderGather(start, map, 'p1', [
      'a',
      'c',
      'b',
    ], const Waypoint.city('C'));
    expect(state.armies.map((a) => a.gatherId).toSet(), {'gather-1'});
    state = state.copyWith(
      armies: [
        for (final a in state.armies)
          a.id == 'a' ? a.copyWith(progress: 0.5) : a,
      ],
    );
    state = hours(state, 8); // a is there, b on its way
    expect(state.armies.map((a) => a.id), ['b', 'c']);
    expect(men(state.armies.last), 3000);
    expect(state.armies.last.gatherId, isNotNull); // it still waits for b
    state = hours(state, 8);
    final one = state.armies.single;
    expect(men(one), 6000);
    expect(one.provinceId, 'C');
    expect(one.gatherId, isNull); // done
  });

  test('at a spot on a road, from both ends', () {
    final state = hours(
      orderGather(game([at('a', 'C', 1000), at('b', 'E', 2000)]), map, 'p1', [
        'a',
        'b',
      ], const Waypoint.onRoad('r7', 6)),
      12,
    );
    final one = state.armies.single;
    expect(men(one), 3000);
    expect(one.roadId, 'r7');
    expect(
      kmFromA(map.road('r7'), one.provinceId, one.progress),
      closeTo(6, 1e-6),
    );
  });

  test('another order takes an army out; the last one is left free', () {
    var state = orderGather(
      game([at('a', 'A', 1000), at('b', 'B', 3000)]),
      map,
      'p1',
      ['a', 'b'],
      const Waypoint.city('C'),
    );
    state = orderMove(state, map, 'p1', 'b', 'E');
    state = hours(state, 1);
    expect(state.armies.map((a) => a.gatherId), [null, null]);
    state = hours(state, 40);
    expect(state.armies, hasLength(2));
  });

  test('two orders at the same time stay apart', () {
    var state = game([
      at('a', 'A', 1000),
      at('b', 'A', 1000),
      at('c', 'B', 1000),
      at('d', 'B', 1000),
    ]);
    state = orderGather(state, map, 'p1', ['a', 'c'], const Waypoint.city('C'));
    state = orderGather(state, map, 'p1', ['b', 'd'], const Waypoint.city('C'));
    state = hours(state, 16);
    expect(state.armies.map(men), [2000, 2000]);
  });

  test('at an enemy city: they fight, then merge', () {
    final base = game([
      at('a', 'A', 8000),
      at('b', 'B', 8000),
      at('e', 'C', 8000, owner: 'p2'),
    ]);
    var state = base.copyWith(
      provinces: {
        ...base.provinces,
        'C': ProvinceState(ownerId: 'p2', recruitmentPaused: true),
      },
    );
    state = orderGather(state, map, 'p1', ['a', 'b'], const Waypoint.city('C'));
    // Until they fight there, both.
    while (state.battles.isEmpty) {
      state = hours(state, 1);
    }
    state = hours(state, 2);
    expect(state.battles, isNotEmpty);
    expect(state.armies.where((a) => a.ownerId == 'p1'), hasLength(2));
    while (state.battles.isNotEmpty) {
      state = hours(state, 1);
    }
    state = hours(state, 1);
    expect(state.armies.where((a) => a.ownerId == 'p1'), hasLength(1));
    expect(state.provinces['C']!.ownerId, 'p1');
  });

  test('a beaten army leaves the order', () {
    final base = game([
      at('a', 'A', 1000, morale: 26),
      at('b', 'B', 1000),
      at('e', 'C', 20000, owner: 'p2'),
    ]);
    var state = base.copyWith(
      provinces: {
        ...base.provinces,
        'C': ProvinceState(ownerId: 'p2', recruitmentPaused: true),
      },
    );
    state = orderGather(state, map, 'p1', ['a', 'b'], const Waypoint.city('C'));
    while (state.events.whereType<ArmyBroke>().isEmpty) {
      state = hours(state, 1);
    }
    final gone = state.events.whereType<ArmyBroke>().first.armyName;
    expect(state.armies.firstWhere((a) => a.name == gone).gatherId, isNull);
  });

  test('saved and read back; not one army alone, nor another player\'s', () {
    final state = game([at('a', 'A', 1000), at('b', 'B', 1000)]);
    const place = Waypoint.city('C');
    final sent = orderGather(state, map, 'p1', ['a', 'b'], place);
    final json =
        jsonDecode(jsonEncode(gameStateToJson(sent))) as Map<String, dynamic>;
    expect(gameStateFromJson(json).armies.first.gatherId, 'gather-1');
    expect(
      () => orderGather(state, map, 'p1', ['a'], place),
      throwsArgumentError,
    );
    expect(
      () => orderGather(state, map, 'p2', ['a', 'b'], place),
      throwsStateError,
    );
  });
}
