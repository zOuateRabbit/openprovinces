import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game: Westmark (p1) owns A and B, Eastholm (p2) owns E and D,
  /// Midvale (C) is neutral. Each capital has a garrison of 10,000.
  GameState game() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    extraOwners: {'B': 'p1', 'D': 'p2'},
  );

  /// [state] with province [id] given to [ownerId], at full morale.
  GameState give(GameState state, String id, String ownerId) => state.copyWith(
    provinces: {
      ...state.provinces,
      id: ProvinceState(ownerId: ownerId),
    },
  );

  group('recruitsPerDay', () {
    test('own capital: base × 3', () {
      expect(recruitsPerDay(game(), map, 'A'), 1500); // 500 × 3
    });

    test('other own province: base', () {
      expect(recruitsPerDay(game(), map, 'B'), 300);
    });

    test('neutral: nothing', () {
      expect(recruitsPerDay(game(), map, 'C'), 0);
    });

    test("a captured enemy capital: base only", () {
      // Eastholm given to Westmark, and Eastholm's army gone (otherwise the
      // city would count as occupied).
      final given = give(game(), 'E', 'p1');
      final state = given.copyWith(armies: [given.armies[0]]);
      expect(recruitsPerDay(state, map, 'E'), 500);
    });

    test('low morale recruits less', () {
      final state = game().copyWith(
        provinces: {
          ...game().provinces,
          'B': ProvinceState(ownerId: 'p1', morale: 20),
        },
      );
      expect(recruitsPerDay(state, map, 'B'), closeTo(60, 1e-9)); // 300 × 20 %
    });

    test('occupied (an enemy army in the city): × 0.25', () {
      final state = game();
      final occupied = state.copyWith(
        armies: [state.armies[0], state.armies[1].enterCity('A')],
      );
      expect(recruitsPerDay(occupied, map, 'A'), 375); // 1500 × 0.25
    });
  });

  group('recruit', () {
    test('one day: whole men join the garrison', () {
      final after = recruit(game(), map, const Duration(days: 1));
      expect(after.provinces['A']!.garrison, {'infantry': 11500});
      expect(after.provinces['B']!.garrison, {'infantry': 300});
      expect(after.provinces['C']!.garrison, isEmpty);
    });

    test('fractions add up across advances', () {
      // Northwood at 300 men/day: 12.5 per hour.
      var state = recruit(game(), map, const Duration(hours: 1));
      expect(state.provinces['B']!.garrison, {'infantry': 12});
      expect(state.provinces['B']!.recruitment, closeTo(0.5, 1e-9));
      state = recruit(state, map, const Duration(hours: 1));
      expect(state.provinces['B']!.garrison, {'infantry': 25});
      expect(state.provinces['B']!.recruitment, closeTo(0, 1e-9));
    });
  });
}
