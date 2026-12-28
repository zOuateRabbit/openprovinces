import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// Westmark (p1) in A, Eastholm (p2) in E, the other cities neutral with
  /// [garrison] men. Westmark's 1st Army, with [guns] guns and fire mode
  /// [mode], stands on the A–C road at [km] from A (C is 50 km from A).
  GameState game({
    int guns = 5,
    FireMode mode = FireMode.atWill,
    double km = 30,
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
                      progress: km / 50,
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
    expect(rangeFactor(0), 1);
    expect(rangeFactor(15), 0.5);
    expect(rangeFactor(gunRangeKm), 0);
    expect(rangeFactor(45), 0);
  });

  test('firing at will: the nearest target within range is shelled', () {
    // 20 km from C's neutral garrison; A, its own capital, is 30 km away.
    final start = game();
    expect(targetsInRange(start, map, army(start, 'army-1')!).single, (
      armyId: null,
      provinceId: 'C',
      ownerId: neutralSide,
      men: 1000,
      km: 20.0,
    ));
    // It opens fire at once.
    expect(
      barrageOf(advance(start, map, Duration.zero), 'army-1')!.startedAt,
      start.gameTime,
    );
    final state = advance(start, map, const Duration(days: 2));
    final barrage = barrageOf(state, 'army-1')!;
    expect(barrage.provinceId, 'C');
    expect(barrage.targetArmyId, isNull);
    expect(barrage.lost, 1000 - garrisonOf(state, 'C'));
    // About 5 guns × 100 × 1/3 a day: some 170 men a day.
    expect(barrage.lost, inInclusiveRange(260, 410));
    expect(state.provinces['C']!.ownerId, isNull); // shelling doesn't take it
  });

  test('closer, the guns do more harm', () {
    final far = advance(game(km: 30), map, const Duration(days: 2));
    final near = advance(game(km: 45), map, const Duration(days: 2));
    expect(
      barrageOf(near, 'army-1')!.lost,
      greaterThan(2 * barrageOf(far, 'army-1')!.lost),
    );
  });

  test('no fire: out of range, holding fire, marching, or no guns', () {
    for (final state in [
      game(km: 15), // 35 km from C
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

    // Eastholm's army, with guns, 10 km from Westmark's on the same road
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
                      progress: 10 / 50, // 40 km from A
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
    var state = game(guns: 50, km: 45, garrison: 0);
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

  test('setFireMode: only the owner', () {
    final state = setFireMode(game(), 'p1', 'army-1', FireMode.hold);
    expect(army(state, 'army-1')!.fireMode, FireMode.hold);
    expect(
      () => setFireMode(state, 'p2', 'army-1', FireMode.atWill),
      throwsStateError,
    );
    // A new army returns fire.
    expect(army(game(), 'army-2')!.fireMode, FireMode.returnFire);
  });
}
