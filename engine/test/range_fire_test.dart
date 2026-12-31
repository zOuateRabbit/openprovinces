import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// Westmark (p1) in A, Eastholm (p2) in E, the other cities neutral with
  /// [garrison] men. Westmark's 1st Army, with [guns] guns and fire mode
  /// [mode], stands on the A–C road at [km] from A (C is 15 km from A).
  GameState game({
    int guns = 5,
    FireMode mode = FireMode.atWill,
    double km = 7,
    bool moving = false,
    int garrison = 1000,
  }) {
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
      cityGarrison: garrison,
    );
    return state.copyWith(
      armies: [
        for (final a in state.armies)
          a.id == 'army-1'
              ? a
                    .startRoad('r2', const [])
                    .copyWith(
                      progress: km / 15,
                      moving: moving,
                      guns: guns,
                      fireMode: mode,
                    )
              : a,
      ],
    );
  }

  int garrisonOf(GameState state, String id) =>
      troopCount(state.provinces[id]!.garrison);

  Army? army(GameState state, String id) =>
      state.armies.where((a) => a.id == id).firstOrNull;

  test('the damage falls evenly with distance', () {
    expect(rangeDamageAt(5, 100, 6), closeTo(250, 1e-9));
    expect(rangeDamageAt(5, 50, 0), closeTo(250, 1e-9));
    expect(rangeFactor(0), 1);
    expect(rangeFactor(6), 0.5);
    expect(rangeFactor(gunRangeKm), 0);
    expect(rangeFactor(20), 0);
  });

  test('firing at will: the nearest target within range is shelled', () {
    // 8 km from C's neutral garrison; A, its own capital, is 7 km away.
    final start = game();
    expect(targetsInRange(start, map, army(start, 'army-1')!).single, (
      armyId: null,
      provinceId: 'C',
      ownerId: neutralSide,
      men: 1000,
      km: 8.0,
      range: gunRangeKm, // a flat map
      cover: 1.5, // a hills city: 1.25 × 1.2
    ));
    // It opens fire at once.
    expect(
      barrageOf(advance(start, map, Duration.zero), 'army-1')!.startedAt,
      start.gameTime,
    );
    // From a spot it could move to: Midvale 1 km away; Northwood (15, 0)
    // 15 km away, out of range.
    expect(
      [
        for (final t in targetsFrom(
          start,
          map,
          const Point(14, 15),
          'p1',
          height: 0,
        ))
          t.km,
      ],
      [1.0],
    );
    final state = advance(start, map, const Duration(days: 2));
    final barrage = barrageOf(state, 'army-1')!;
    expect(barrage.provinceId, 'C');
    expect(barrage.targetArmyId, isNull);
    expect(barrage.lost, 1000 - garrisonOf(state, 'C'));
    // About 5 guns × 100 × 1/3 a day (8 of 12 km) ÷ 1.5 for the city's
    // cover: some 110 men a day.
    expect(barrage.cover, 1.5);
    expect(barrage.lost, inInclusiveRange(170, 280));
    expect(state.provinces['C']!.ownerId, isNull); // shelling doesn't take it
  });

  group('cover', () {
    test("a city's defence bonus: the city, its terrain, its fortress", () {
      final state = game();
      expect(coverOf(state, map, 'C'), closeTo(1.5, 1e-9)); // hills
      final fort = state.copyWith(
        provinces: {
          ...state.provinces,
          'C': state.provinces['C']!.copyWith(buildings: {Building.fortress}),
        },
      );
      expect(coverOf(fort, map, 'C'), closeTo(1.8, 1e-9)); // × 1.2
      expect(rangeDamageAt(5, 100, 0, cover: 2), closeTo(250, 1e-9));
    });

    test('a fortress cuts the shelling of its garrison', () {
      final bare = advance(game(), map, const Duration(days: 2));
      final fort = game().copyWith(
        provinces: {
          ...game().provinces,
          'C': game().provinces['C']!.copyWith(buildings: {Building.fortress}),
        },
      );
      final shelled = advance(fort, map, const Duration(days: 2));
      // The same luck: ÷ 1.2 more, give or take the rounding.
      expect(
        barrageOf(bare, 'army-1')!.lost / barrageOf(shelled, 'army-1')!.lost,
        closeTo(1.2, 0.03),
      );
    });

    test('armies in a city have its cover; on a road, none', () {
      final state = game();
      final east = state.armies.firstWhere((a) => a.ownerId == 'p2');
      FireTarget eastFrom(GameState s) => targetsFrom(
        s,
        map,
        map.province('E').city,
        'p1',
        height: 0,
      ).firstWhere((t) => t.armyId == east.id);
      expect(eastFrom(state).cover, coverOf(state, map, 'E'));
      final marching = state.copyWith(
        armies: [
          for (final a in state.armies)
            a.id == east.id
                ? a.startRoad(
                    map.roads
                        .firstWhere(
                          (r) => r.provinceA == 'E' || r.provinceB == 'E',
                        )
                        .id,
                    const [],
                  )
                : a,
        ],
      );
      expect(eastFrom(marching).cover, 1);
    });
  });

  test('closer, the guns do more harm', () {
    final far = advance(game(km: 7), map, const Duration(days: 2));
    final near = advance(game(km: 14), map, const Duration(days: 2));
    expect(
      barrageOf(near, 'army-1')!.lost,
      greaterThan(2 * barrageOf(far, 'army-1')!.lost),
    );
  });

  test('no fire: out of range, holding fire, marching, or no guns', () {
    for (final state in [
      game(km: 0), // at Westmark: 15 km from C
      game(mode: FireMode.hold),
      game(guns: 0),
      game(moving: true),
    ]) {
      final after = advance(state, map, const Duration(hours: 3));
      expect(after.barrages, isEmpty);
      expect(garrisonOf(after, 'C'), 1000);
    }
  });

  test('returning fire: never first, but it answers', () {
    // Westmark returns fire: C's garrison doesn't fire, so nothing happens.
    expect(
      advance(
        game(mode: FireMode.returnFire),
        map,
        const Duration(hours: 3),
      ).barrages,
      isEmpty,
    );

    // Eastholm's army, with guns, 6 km from Westmark's on the same road
    // (beyond the 3 km where they would meet and fight a battle)
    // (returning fire, the default); Westmark fires at will at it.
    var state = game(garrison: 0);
    state = state.copyWith(
      armies: [
        for (final a in state.armies)
          a.id == 'army-2'
              ? a
                    .startRoad('r2', const [])
                    .copyWith(
                      provinceId: 'C',
                      progress: 2 / 15, // 13 km from A
                      moving: false,
                      guns: 3,
                    )
              : a,
      ],
    );
    state = advance(state, map, const Duration(hours: 2));
    expect(barrageOf(state, 'army-1')!.targetArmyId, 'army-2');
    expect(barrageOf(state, 'army-2')!.targetArmyId, 'army-1');
    expect(troopCount(army(state, 'army-2')!.units), lessThan(10000));
    expect(troopCount(army(state, 'army-1')!.units), lessThan(10000));
    expect(army(state, 'army-2')!.morale, lessThan(100));
  });

  test('weak fire still kills in time: fractions carry over', () {
    // 1 gun, 11 km from C: 100 × 1/12 = some 8 men a day, ÷ 1.5 for
    // Midvale's cover: 5.6 a day, 0.23 an hour.
    final state = advance(game(guns: 1, km: 4), map, const Duration(days: 3));
    expect(barrageOf(state, 'army-1')!.lost, inInclusiveRange(12, 22));
    expect(barrageOf(state, 'army-1')!.carry, inInclusiveRange(0, 1));
  });

  test('the same men fall whatever the frame sizes', () {
    // From the moment it opens fire (an advance of 0, like a battle).
    final firing = advance(game(), map, Duration.zero);
    final once = advance(firing, map, const Duration(hours: 10));
    var small = firing;
    for (var i = 0; i < 40; i++) {
      small = advance(small, map, const Duration(minutes: 15));
    }
    expect(garrisonOf(small, 'C'), garrisonOf(once, 'C'));
    expect(barrageOf(small, 'army-1')!.lost, barrageOf(once, 'army-1')!.lost);
  });

  test('marching off stops the fire', () {
    var state = advance(game(), map, const Duration(hours: 3));
    expect(state.barrages, hasLength(1));
    state = orderMove(state, map, 'p1', 'army-1', 'A');
    state = advance(state, map, const Duration(hours: 1));
    expect(state.barrages, isEmpty);
  });

  test('an army shelled to its last man is destroyed', () {
    var state = game(guns: 50, km: 13.5, garrison: 0);
    state = state.copyWith(
      armies: [
        for (final a in state.armies)
          a.id == 'army-2'
              ? a.enterCity('C').copyWith(units: const {'infantry': 20})
              : a,
      ],
    );
    state = advance(state, map, const Duration(hours: 6));
    expect(army(state, 'army-2'), isNull);
    expect(state.events.whereType<ArmyDestroyed>().single.armyName, '1st Army');
    expect(state.barrages, isEmpty);
  });

  group('shelling events', () {
    test('one start while its hours go on, an end when it marches off', () {
      final start = advance(game(), map, Duration.zero); // it opens fire
      var state = advance(start, map, const Duration(hours: 3));
      final started = state.events.whereType<ShellingStarted>().single;
      expect(started.time, start.gameTime);
      expect(started.provinceId, 'C');
      expect(started.ownerId, 'p1');
      expect(started.armyName, '1st Army');
      expect(started.targetOwnerId, neutralSide);
      expect(started.targetArmyName, isNull); // the garrison
      expect(state.events.whereType<ShellingEnded>(), isEmpty);

      state = orderMove(state, map, 'p1', 'army-1', 'A');
      state = advance(state, map, const Duration(hours: 1));
      final ended = state.events.whereType<ShellingEnded>().single;
      expect(ended.men, 1000 - garrisonOf(state, 'C')); // all it killed
      expect(ended.startedAt, start.gameTime);
      expect(ended.provinceId, 'C');
      expect(ended.targetArmyName, isNull);
    });

    test('an army shelled to its last man: its name is kept', () {
      var state = game(guns: 50, km: 13.5, garrison: 0);
      state = state.copyWith(
        armies: [
          for (final a in state.armies)
            a.id == 'army-2'
                ? a.enterCity('C').copyWith(units: const {'infantry': 20})
                : a,
        ],
      );
      state = advance(state, map, const Duration(hours: 6));
      final started = state.events.whereType<ShellingStarted>().single;
      expect(started.targetOwnerId, 'p2');
      expect(started.targetArmyName, '1st Army');
      final ended = state.events.whereType<ShellingEnded>().single;
      expect(ended.men, 20);
      expect(ended.targetArmyName, '1st Army'); // gone, still named
    });

    test('a new fire mode ends it at once', () {
      final firing = advance(game(), map, const Duration(hours: 2));
      final held = setFireMode(firing, 'p1', 'army-1', FireMode.hold);
      final ended = held.events.last as ShellingEnded;
      expect(ended.time, firing.gameTime);
      expect(ended.men, barrageOf(firing, 'army-1')!.lost);
    });
  });

  test('setFireMode: only the owner', () {
    final state = setFireMode(game(), 'p1', 'army-1', FireMode.hold);
    expect(army(state, 'army-1')!.fireMode, FireMode.hold);
    expect(
      () => setFireMode(state, 'p2', 'army-1', FireMode.atWill),
      throwsStateError,
    );
    // A new mode stops the barrage at once (while paused too).
    final firing = advance(game(), map, const Duration(hours: 2));
    expect(firing.barrages, hasLength(1));
    final held = setFireMode(firing, 'p1', 'army-1', FireMode.hold);
    expect(held.barrages, isEmpty);
    expect(setFireMode(firing, 'p1', 'army-1', FireMode.atWill), same(firing));

    // A new army returns fire.
    expect(army(game(), 'army-2')!.fireMode, FireMode.returnFire);
  });

  group('orderBombard', () {
    const midvale = BombardTarget(provinceId: 'C');

    test('it goes to the soonest spot that far, then shells its target', () {
      // From Westmark, 15 km from Midvale: 6 km short of it on r2 (other
      // spots 6 km away are past Midvale).
      var state = orderBombard(
        game(km: 0, mode: FireMode.returnFire),
        map,
        'p1',
        'army-1',
        midvale,
        6,
      );
      final sent = army(state, 'army-1')!;
      expect(sent.roadId, 'r2');
      expect(sent.stopKm, closeTo(9, 1e-9));
      expect(sent.bombard, midvale);
      state = advance(state, map, const Duration(days: 1));
      expect(army(state, 'army-1')!.moving, isFalse);
      expect(army(state, 'army-1')!.progress, closeTo(0.6, 1e-9));
      // Returning fire, yet it fires: the order.
      expect(barrageOf(state, 'army-1')!.provinceId, 'C');
    });

    test('locked on its target, even with a larger one as near', () {
      // Eastholm's army in Midvale too, 8 km away like its garrison: firing
      // at will, the guns pick the larger, the army.
      var state = game();
      state = state.copyWith(
        armies: [
          for (final a in state.armies) a.id == 'army-2' ? a.enterCity('C') : a,
        ],
      );
      state = advance(state, map, Duration.zero);
      expect(barrageOf(state, 'army-1')!.targetArmyId, 'army-2');
      // Already within 10 km: it stays, and turns to the garrison.
      state = orderBombard(state, map, 'p1', 'army-1', midvale, 10);
      expect(army(state, 'army-1')!.moving, isFalse);
      state = advance(state, map, const Duration(hours: 2));
      final barrage = barrageOf(state, 'army-1')!;
      expect(barrage.targetArmyId, isNull);
      expect(barrage.provinceId, 'C');
    });

    test('a move or a fire mode cancels it; held fire turns to return', () {
      final ordered = orderBombard(
        game(mode: FireMode.hold),
        map,
        'p1',
        'army-1',
        midvale,
        10,
      );
      expect(army(ordered, 'army-1')!.fireMode, FireMode.returnFire);
      final moved = orderMove(ordered, map, 'p1', 'army-1', 'A');
      expect(army(moved, 'army-1')!.bombard, isNull);
      final mode = setFireMode(ordered, 'p1', 'army-1', FireMode.atWill);
      expect(army(mode, 'army-1')!.bombard, isNull);
      expect(
        () => orderBombard(game(guns: 0), map, 'p1', 'army-1', midvale, 6),
        throwsStateError,
      );
    });

    test('dropped when its target is gone', () {
      final ordered = orderBombard(game(), map, 'p1', 'army-1', midvale, 10);
      final emptied = ordered.copyWith(
        provinces: {
          ...ordered.provinces,
          'C': ordered.provinces['C']!.copyWith(garrison: const {}),
        },
      );
      final after = advance(emptied, map, Duration.zero);
      expect(army(after, 'army-1')!.bombard, isNull);
    });
  });
}
