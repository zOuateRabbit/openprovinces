import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game: Westmark (p1) owns A and B, Eastholm (p2) owns E and D,
  /// Midvale (C) is neutral. Each capital holds its army.
  GameState game() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    extraOwners: {'B': 'p1', 'D': 'p2'},
  );

  /// [state] with Midvale (C) captured by p1, at [morale].
  GameState captureC(GameState state, {double morale = 20}) => state.copyWith(
    provinces: {
      ...state.provinces,
      'C': ProvinceState(ownerId: 'p1', morale: morale),
    },
  );

  /// [state] without Eastholm's army.
  GameState withoutP2(GameState state) => state.copyWith(
    armies: [
      for (final a in state.armies)
        if (a.ownerId != 'p2') a,
    ],
  );

  group('home', () {
    test('a new game\'s provinces are home to their owners', () {
      final state = game();
      expect(state.provinces['A']!.isHome, isTrue);
      expect(state.provinces['D']!.isHome, isTrue);
      expect(state.provinces['C']!.isHome, isFalse); // neutral
    });

    test('a captured province is not home; it keeps its home owner', () {
      // Eastholm's army leaves; Westmark's walks into Southfen (D).
      final start = withoutP2(game());
      final state = captureIfFree(start, start.armies[0], 'D');
      expect(state.provinces['D']!.ownerId, 'p1');
      expect(state.provinces['D']!.homeOwnerId, 'p2');
      expect(state.provinces['D']!.isHome, isFalse);
    });
  });

  group('targetMorale', () {
    test('home, no enemy near: 100', () {
      expect(targetMorale(game(), map, 'A'), 100);
    });

    test('home, an enemy army in a neighbouring city: 80', () {
      // Northwood (B) borders Eastholm (E), where p2's army stands.
      expect(targetMorale(game(), map, 'B'), 80);
    });

    test('captured: 40 + 60 × the share of neighbours its owner holds', () {
      // Midvale's neighbours: A, B (p1), D, E (p2): half → 70.
      final state = withoutP2(captureC(game()));
      expect(targetMorale(state, map, 'C'), 70);
    });

    test('captured, an enemy army on one of its roads: 20 less', () {
      final state = captureC(game());
      final onRoad = state.copyWith(
        armies: [
          state.armies[0],
          state.armies[1].copyWith(roadId: 'r7', moving: true),
        ],
      );
      expect(targetMorale(onRoad, map, 'C'), 50);
    });

    test('neutral: none', () {
      expect(targetMorale(game(), map, 'C'), isNull);
    });
  });

  group('driftMorale', () {
    test('rises 5 a day toward the target', () {
      final state = withoutP2(captureC(game()));
      final after = driftMorale(state, map, const Duration(days: 1));
      expect(after.provinces['C']!.morale, closeTo(25, 1e-9));
    });

    test('falls 5 a day toward the target', () {
      // Northwood threatened: 100 → 80 over 4 days.
      final after = driftMorale(game(), map, const Duration(hours: 12));
      expect(after.provinces['B']!.morale, closeTo(97.5, 1e-9));
    });

    test('stops at the target', () {
      final state = withoutP2(captureC(game(), morale: 68));
      final after = driftMorale(state, map, const Duration(days: 1));
      expect(after.provinces['C']!.morale, 70);
    });

    test('neutral provinces stay put', () {
      final state = game().copyWith(
        provinces: {...game().provinces, 'C': ProvinceState(morale: 30)},
      );
      final after = driftMorale(state, map, const Duration(days: 1));
      expect(after.provinces['C']!.morale, 30);
    });

    test('advance drifts morale too', () {
      final state = withoutP2(captureC(game()));
      final after = advance(state, map, const Duration(days: 2));
      expect(after.provinces['C']!.morale, closeTo(30, 1e-9));
    });
  });
}
