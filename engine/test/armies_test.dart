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
}
