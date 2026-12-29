import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();
  final start = DateTime.utc(1914, 6, 1);

  /// Westmark (p1) owns A (capital) and B (Northwood), with a factory at
  /// [factory] in B (0: none). Stocks: 30.6k money, 28.8k materials.
  GameState game({int factory = 1}) {
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: start,
      extraOwners: {'B': 'p1'},
    );
    if (factory == 0) return state;
    return state.copyWith(
      provinces: {
        ...state.provinces,
        'B': state.provinces['B']!.copyWith(
          levels: {Building.factory: factory},
        ),
      },
    );
  }

  test('a factory makes guns up to the target, one at a time, each paid', () {
    final ordered = setGunTarget(game(), 'p1', 'B', 3);
    expect(ordered.provinces['B']!.targetGuns, 3);
    // The first starts at once, paid then: 2k money, 3k materials.
    expect(ordered.stockOf('p1', Resource.money), closeTo(30600 - 2000, 1e-6));
    expect(
      ordered.stockOf('p1', Resource.materials),
      closeTo(28800 - 3000, 1e-6),
    );
    final gun = ordered.provinces['B']!.makingGun!;
    expect(gun.readyAt, start.add(const Duration(hours: 12))); // level 1

    final half = advance(ordered, map, const Duration(hours: 6));
    expect(gunProgress(half, 'B'), closeTo(0.5, 1e-9));
    expect(half.provinces['B']!.guns, 0);

    // 3 guns in 36 h, each starting when the one before is done; then the
    // factory stops, with an event when the target is reached.
    final done = advance(half, map, const Duration(hours: 31));
    expect(done.provinces['B']!.guns, 3);
    expect(done.provinces['B']!.makingGun, isNull);
    // Paid 3 × 2k, next to the same game making none (and their upkeep
    // since they were made: 20 money a gun a day, a few dozen).
    final idle = advance(
      advance(game(), map, const Duration(hours: 6)),
      map,
      const Duration(hours: 31),
    );
    expect(
      idle.stockOf('p1', Resource.money) - done.stockOf('p1', Resource.money),
      closeTo(6000 + 35, 1),
    );
    final event = done.events.whereType<GunTargetReached>().single;
    expect(event.guns, 3);
    expect(event.time, start.add(const Duration(hours: 36)));
  });

  test('a higher level factory makes them faster: 12 h, 6 h, 3 h', () {
    expect(gunTime(1), const Duration(hours: 12));
    expect(gunTime(2), const Duration(hours: 6));
    expect(gunTime(3), const Duration(hours: 3));
    // Guns chain exactly, whatever the advances' sizes: 5 in 15 h.
    var state = setGunTarget(game(factory: 3), 'p1', 'B', 5);
    for (var i = 0; i < 30; i++) {
      state = advance(state, map, const Duration(minutes: 30));
    }
    expect(state.provinces['B']!.guns, 5);
  });

  test('none without a target, a working factory, or the stock', () {
    final none = advance(game(), map, const Duration(days: 1));
    expect(none.provinces['B']!.guns, 0); // target 0
    final noFactory = setGunTarget(game(factory: 0), 'p1', 'B', 2);
    expect(noFactory.provinces['B']!.makingGun, isNull);
    // Too poor: it waits, unpaid.
    final poor = game().copyWith(
      stocks: {
        ...game().stocks,
        'p1': {for (final r in Resource.values) r: 0.0},
      },
    );
    expect(setGunTarget(poor, 'p1', 'B', 2).provinces['B']!.makingGun, isNull);
  });

  test('only its owner sets it, 0 or more', () {
    expect(() => setGunTarget(game(), 'p1', 'E', 1), throwsStateError);
    expect(() => setGunTarget(game(), 'p1', 'B', -1), throwsArgumentError);
    // Lowered while one is being made: that one still comes.
    var state = setGunTarget(game(), 'p1', 'B', 2);
    state = setGunTarget(state, 'p1', 'B', 0);
    state = advance(state, map, const Duration(hours: 24));
    expect(state.provinces['B']!.guns, 1);
  });

  test('a capture: half the guns change hands; no target, none being made', () {
    var state = setGunTarget(game(), 'p1', 'B', 8);
    state = state.copyWith(
      provinces: {
        ...state.provinces,
        'B': state.provinces['B']!.copyWith(guns: 5),
      },
    );
    final east = state.armies.firstWhere((a) => a.ownerId == 'p2');
    final taken = captureIfFree(
      state,
      east.enterCity('B'),
      'B',
    ).provinces['B']!;
    expect(taken.guns, 2); // half of 5, rounded down
    expect(taken.makingGun, isNull);
    expect(taken.targetGuns, 0);
    expect(taken.works(Building.factory), isFalse); // damaged
  });

  group('in armies', () {
    /// [state] with [guns] guns in A, where Westmark's army-1 stands.
    GameState gunsInA(GameState state, int guns) => state.copyWith(
      provinces: {
        ...state.provinces,
        'A': state.provinces['A']!.copyWith(guns: guns),
      },
    );

    Army army1(GameState state) =>
        state.armies.firstWhere((a) => a.id == 'army-1');

    test('an army takes guns from its city, and leaves them', () {
      var state = takeGuns(gunsInA(game(), 5), 'p1', 'army-1', 3);
      expect(army1(state).guns, 3);
      expect(state.provinces['A']!.guns, 2);
      state = leaveGuns(state, 'p1', 'army-1', 1);
      expect(army1(state).guns, 2);
      expect(state.provinces['A']!.guns, 3);
      expect(() => takeGuns(state, 'p1', 'army-1', 4), throwsStateError);
      expect(() => leaveGuns(state, 'p1', 'army-1', 3), throwsStateError);
      expect(() => takeGuns(state, 'p2', 'army-1', 1), throwsStateError);
    });

    test('its gun target follows guns moved by hand', () {
      expect(army1(game()).targetGuns, 0); // the guns it starts with
      var state = takeGuns(gunsInA(game(), 5), 'p1', 'army-1', 3);
      expect(army1(state).targetGuns, 3);
      state = leaveGuns(state, 'p1', 'army-1', 1);
      expect(army1(state).targetGuns, 2);
      // No target: it stays none.
      state = setArmyGunTarget(state, 'p1', 'army-1', null);
      state = takeGuns(state, 'p1', 'army-1', 1);
      expect(army1(state).targetGuns, isNull);
    });

    test('standing in its city: takes guns up to its target, leaves extra', () {
      var state = setArmyGunTarget(gunsInA(game(), 10), 'p1', 'army-1', 4);
      state = advance(state, map, const Duration(minutes: 1));
      expect(army1(state).guns, 4);
      expect(state.provinces['A']!.guns, 6);
      // Lowered: it leaves the ones above it.
      state = setArmyGunTarget(state, 'p1', 'army-1', 1);
      state = advance(state, map, const Duration(minutes: 1));
      expect(army1(state).guns, 1);
      expect(state.provinces['A']!.guns, 9);
      // More than the city has: it takes what there is.
      state = setArmyGunTarget(state, 'p1', 'army-1', 50);
      state = advance(state, map, const Duration(minutes: 1));
      expect(army1(state).guns, 10);
      expect(state.provinces['A']!.guns, 0);
    });

    test('passing through one of its cities, it resupplies there', () {
      var state = game().copyWith(
        provinces: {
          ...game().provinces,
          'B': game().provinces['B']!.copyWith(guns: 4),
        },
      );
      state = setArmyGunTarget(state, 'p1', 'army-1', 4);
      state = orderMove(state, map, 'p1', 'army-1', 'B');
      state = orderAddStop(
        state,
        map,
        'p1',
        'army-1',
        const Waypoint.city('E'),
      );
      // Through Northwood (21.2 km, 0.85 days), on toward Eastholm.
      state = advance(state, map, const Duration(days: 1));
      expect(army1(state).roadId, 'r6');
      expect(army1(state).guns, 4);
      expect(state.provinces['B']!.guns, 0);
    });

    test('no target, no change; only its owner sets it, 0 or more', () {
      var state = setArmyGunTarget(gunsInA(game(), 10), 'p1', 'army-1', null);
      state = advance(state, map, const Duration(minutes: 1));
      expect(army1(state).guns, 0);
      expect(
        () => setArmyGunTarget(state, 'p2', 'army-1', 1),
        throwsStateError,
      );
      expect(
        () => setArmyGunTarget(state, 'p1', 'army-1', -1),
        throwsArgumentError,
      );
    });

    test('disbanding an army leaves its guns in the city', () {
      final state = takeGuns(gunsInA(game(), 5), 'p1', 'army-1', 3);
      final men = troopCount(army1(state).units);
      final gone = leaveGarrison(state, 'p1', 'army-1', men);
      expect(gone.armies.where((a) => a.id == 'army-1'), isEmpty);
      expect(gone.provinces['A']!.guns, 5);
    });

    test('an army with guns marches at 15 km a day', () {
      final state = takeGuns(gunsInA(game(), 1), 'p1', 'army-1', 1);
      expect(armySpeed(army1(state)), 15);
      expect(armySpeed(army1(state).copyWith(forcedMarch: true)), 22.5);
    });

    test('guns are lost in step with men, fractions adding up', () {
      // 15 % of 10 guns: 1.5, so 1 gun and half a gun of wear.
      final first = gunsAfterLosses(10, 0, 1000, 150);
      expect(first.guns, 9);
      expect(first.wear, closeTo(0.5, 1e-9));
      // 50 of 850 more: 0.53 + 0.5 makes another whole gun.
      final second = gunsAfterLosses(first.guns, first.wear, 850, 50);
      expect(second.guns, 8);
      expect(gunsAfterLosses(8, 0.3, 100, 100).guns, 0); // no men, no guns
    });

    /// Westmark's army-1 (with [guns] guns) against a 3,000-man Eastholm
    /// army in Midvale, for [hours].
    GameState fight(int guns, int hours) {
      var state = gunsInA(game(), guns);
      if (guns > 0) state = takeGuns(state, 'p1', 'army-1', guns);
      state = state.copyWith(
        armies: [
          for (final a in state.armies) a.id == 'army-1' ? a.enterCity('C') : a,
          Army(
            id: 'army-9',
            name: 'Test Army',
            ownerId: 'p2',
            units: const {'infantry': 3000},
            provinceId: 'C',
          ),
        ],
      );
      return advance(
        advance(state, map, Duration.zero),
        map,
        Duration(hours: hours),
      );
    }

    test('guns fight like 100 men each, and fall with their army', () {
      int eastLost(GameState s) => s.finishedBattles.isNotEmpty
          ? s.finishedBattles.first.battle.lossesTotal['p2'] ?? 0
          : s.battles.first.lossesTotal['p2'] ?? 0;
      final without = fight(0, 2);
      final with20 = fight(20, 2);
      expect(eastLost(with20), greaterThan(eastLost(without)));
      // The report's side counts its guns.
      final sides = battleSides(with20, with20.battles.first);
      expect(
        sides.firstWhere((s) => s.playerId == 'p1').guns,
        army1(with20).guns,
      );
    });

    test('a long fight: the army loses guns as it loses men', () {
      final before = fight(20, 0);
      final men = troopCount(army1(before).units);
      final after = fight(20, 5 * 24); // won by then
      final left = troopCount(army1(after).units);
      expect(left, lessThan(men));
      // The same share of guns, give or take the one gun of wear.
      expect(army1(after).guns, closeTo(20 * left / men, 1));
    });
  });
}
