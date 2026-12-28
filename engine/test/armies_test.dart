import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game: Westmark (p1) owns A (garrison 10,000, "1st Army" army-1)
  /// and B (no garrison); Eastholm (p2) owns E and D.
  GameState game() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    extraOwners: {'B': 'p1', 'D': 'p2'},
  );

  Army armyById(GameState state, String id) =>
      state.armies.firstWhere((a) => a.id == id);

  group('raiseArmy', () {
    test('takes men from the garrison into a new, named army', () {
      final state = raiseArmy(game(), 'p1', 'A', 4000);
      final army = armyById(state, 'army-3');
      expect(army.name, '2nd Army'); // Westmark already has its 1st Army
      expect(army.ownerId, 'p1');
      expect(army.units, {'infantry': 4000});
      expect(army.provinceId, 'A');
      expect(state.provinces['A']!.garrison, {'infantry': 6000});
      expect(state.nextArmyNumber, 4);
    });

    test('more men than the garrison has throws', () {
      expect(() => raiseArmy(game(), 'p1', 'A', 20000), throwsStateError);
    });

    test("in someone else's province throws", () {
      expect(() => raiseArmy(game(), 'p1', 'E', 1000), throwsStateError);
    });

    test('names skip the ones already used', () {
      var state = raiseArmy(game(), 'p1', 'A', 1000); // 2nd Army
      state = raiseArmy(state, 'p1', 'A', 1000); // 3rd Army
      // Disband the 2nd Army: its name becomes free again.
      state = leaveGarrison(state, 'p1', 'army-3', 1000);
      state = raiseArmy(state, 'p1', 'A', 1000);
      expect(armyById(state, 'army-5').name, '2nd Army');
    });
  });

  test('reinforce: men from the garrison into the army', () {
    final state = reinforce(game(), 'p1', 'army-1', 3000);
    expect(armyById(state, 'army-1').units, {'infantry': 13000});
    expect(state.provinces['A']!.garrison, {'infantry': 7000});
  });

  group('leaveGarrison', () {
    test('some men: from the army into the garrison', () {
      final state = leaveGarrison(game(), 'p1', 'army-1', 2000);
      expect(armyById(state, 'army-1').units, {'infantry': 8000});
      expect(state.provinces['A']!.garrison, {'infantry': 12000});
    });

    test('all its men: the army is disbanded', () {
      final state = leaveGarrison(game(), 'p1', 'army-1', 10000);
      expect(state.armies.any((a) => a.id == 'army-1'), isFalse);
      expect(state.provinces['A']!.garrison, {'infantry': 20000});
    });
  });

  test('an army on a road cannot reinforce', () {
    final ordered = orderMove(game(), map, 'p1', 'army-1', 'C');
    expect(() => reinforce(ordered, 'p1', 'army-1', 1000), throwsStateError);
  });

  group('troop target', () {
    /// [state] with army-1 down to [men], and garrisons as given.
    GameState weakened(
      GameState state,
      int men, {
      Map<String, int> garrisons = const {},
    }) => state.copyWith(
      armies: [
        for (final a in state.armies)
          a.id == 'army-1' ? a.copyWith(units: {'infantry': men}) : a,
      ],
      provinces: {
        ...state.provinces,
        for (final MapEntry(key: id, value: n) in garrisons.entries)
          id: state.provinces[id]!.copyWith(garrison: {'infantry': n}),
      },
    );

    test('an army starts with its size as its target', () {
      final start = armyById(game(), 'army-1');
      expect(start.targetMen, troopCount(start.units));
      final raised = armyById(raiseArmy(game(), 'p1', 'A', 4000), 'army-3');
      expect(raised.targetMen, 4000);
    });

    test('standing in its own city, it refills from the garrison', () {
      final target = armyById(game(), 'army-1').targetMen!;
      final state = refillArmies(
        weakened(game(), target - 3000, garrisons: {'A': 5000}),
      );
      expect(troopCount(armyById(state, 'army-1').units), target);
      expect(state.provinces['A']!.garrison, {'infantry': 2000});
    });

    test('a small garrison gives all it has', () {
      final target = armyById(game(), 'army-1').targetMen!;
      final state = refillArmies(
        weakened(game(), target - 3000, garrisons: {'A': 1000}),
      );
      expect(troopCount(armyById(state, 'army-1').units), target - 2000);
      expect(state.provinces['A']!.garrison, {'infantry': 0});
    });

    test('advance refills it, slice after slice', () {
      final target = armyById(game(), 'army-1').targetMen!;
      final state = advance(
        weakened(game(), target - 3000, garrisons: {'A': 5000}),
        map,
        const Duration(hours: 1),
      );
      expect(troopCount(armyById(state, 'army-1').units), target);
    });

    test("no target, or someone else's city: no refill", () {
      var state = weakened(game(), 1000, garrisons: {'A': 5000});
      state = setTroopTarget(state, 'p1', 'army-1', null);
      expect(troopCount(armyById(refillArmies(state), 'army-1').units), 1000);
      final inE = weakened(game(), 1000, garrisons: {'E': 5000}).copyWith(
        armies: [
          for (final a in game().armies)
            a.id == 'army-1'
                ? a.copyWith(units: {'infantry': 1000}).enterCity('E')
                : a,
        ],
      );
      expect(refillArmies(inE).provinces['E']!.garrison, {'infantry': 5000});
    });

    test('passing through one of its own cities, it refills there', () {
      var state = weakened(game(), 1000, garrisons: {'B': 2000});
      state = orderMove(state, map, 'p1', 'army-1', 'B');
      state = orderAddStop(
        state,
        map,
        'p1',
        'army-1',
        const Waypoint.city('E'),
      );
      // Through Northwood (21.2 km, 0.85 days), not yet at Eastholm.
      state = advance(state, map, const Duration(days: 1));
      final army = armyById(state, 'army-1');
      expect(army.roadId, 'r6');
      expect(troopCount(army.units), greaterThanOrEqualTo(3000));
    });

    test('moving men by hand moves the target', () {
      final target = armyById(game(), 'army-1').targetMen!;
      var state = leaveGarrison(game(), 'p1', 'army-1', 2000);
      expect(armyById(state, 'army-1').targetMen, target - 2000);
      state = reinforce(state, 'p1', 'army-1', 5000);
      expect(armyById(state, 'army-1').targetMen, target + 3000);
    });

    test('setTroopTarget sets it, and checks the order', () {
      final state = setTroopTarget(game(), 'p1', 'army-1', 12000);
      expect(armyById(state, 'army-1').targetMen, 12000);
      expect(
        () => setTroopTarget(game(), 'p2', 'army-1', 100),
        throwsStateError,
      );
      expect(
        () => setTroopTarget(game(), 'p1', 'army-1', 0),
        throwsArgumentError,
      );
    });
  });
}
