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

    test('advance drifts morale too (and nothing rebels above 30)', () {
      final state = withoutP2(captureC(game()));
      final after = advance(state, map, const Duration(days: 2));
      expect(after.provinces['C']!.morale, closeTo(30, 1e-9));
    });
  });

  group('restArmies', () {
    /// [state] with Westmark's army at [morale], moved to [provinceId].
    GameState tired(GameState state, String provinceId, double morale) =>
        state.copyWith(
          armies: [
            state.armies[0].enterCity(provinceId).copyWith(morale: morale),
            ...state.armies.skip(1),
          ],
        );

    test('in an own city: +25 a day', () {
      final state = tired(game(), 'B', 50);
      final after = restArmies(state, const Duration(hours: 12));
      expect(after.armies[0].morale, closeTo(62.5, 1e-9));
    });

    test('up to 100', () {
      final state = tired(game(), 'A', 98);
      final after = restArmies(state, const Duration(days: 1));
      expect(after.armies[0].morale, 100);
    });

    test('not in a neutral or enemy city, nor on a road', () {
      final inNeutral = tired(game(), 'C', 50);
      expect(
        restArmies(inNeutral, const Duration(days: 1)).armies[0].morale,
        50,
      );
      final start = game();
      final onRoad = start.copyWith(
        armies: [
          start.armies[0].copyWith(roadId: 'r2', morale: 50),
          ...start.armies.skip(1),
        ],
      );
      expect(restArmies(onRoad, const Duration(days: 1)).armies[0].morale, 50);
    });

    test('not while fighting', () {
      // Eastholm's army in Westmark's capital: a battle there.
      final start = tired(game(), 'A', 50);
      final state = startBattles(
        start.copyWith(
          armies: [start.armies[0], start.armies[1].enterCity('A')],
        ),
      );
      expect(state.battles, isNotEmpty);
      expect(restArmies(state, const Duration(days: 1)).armies[0].morale, 50);
    });
  });

  group('rebelChance', () {
    test('captured, morale 20, unguarded: 10 % a day', () {
      final state = withoutP2(captureC(game()));
      expect(rebelChance(state, 'C'), closeTo(0.10, 1e-9));
    });

    test('at 30 or more: none', () {
      final state = withoutP2(captureC(game(), morale: 30));
      expect(rebelChance(state, 'C'), 0);
    });

    test("one of the owner's armies in the city: none", () {
      final state = captureC(game());
      final guarded = state.copyWith(armies: [state.armies[0].enterCity('C')]);
      expect(rebelChance(guarded, 'C'), 0);
    });

    test('home provinces never rebel', () {
      final state = game().copyWith(
        provinces: {
          ...game().provinces,
          'B': game().provinces['B']!.copyWith(morale: 0),
        },
      );
      expect(rebelChance(state, 'B'), 0);
    });
  });

  group('rebel', () {
    /// The first story midnight from the start on which [provinceId], at a
    /// 30 % chance, rebels (rolled == true) or stays (rolled == false).
    DateTime dayWhen(
      GameState state,
      String provinceId, {
      required bool rolled,
    }) {
      for (var d = 1; d < 100; d++) {
        final at = DateTime.utc(1914, 6, 1 + d);
        final key = 'rebel:$provinceId:${at.year}-${at.month}-${at.day}';
        if ((roll(state.randomSeed, key) < 0.29) == rolled) return at;
      }
      fail('no such day in 100');
    }

    test('a captured neutral city rebels: free again, garrison lost', () {
      final captured = withoutP2(captureC(game(), morale: 0));
      final state = captured.copyWith(
        provinces: {
          ...captured.provinces,
          'C': captured.provinces['C']!.copyWith(
            garrison: {'infantry': 501},
            recruitment: 0.5,
          ),
        },
      );
      final at = dayWhen(state, 'C', rolled: true);
      final after = rebel(state, map, at);
      final midvale = after.provinces['C']!;
      expect(midvale.ownerId, isNull);
      expect(midvale.previousOwnerId, 'p1');
      expect(midvale.morale, rebelledMorale);
      expect(midvale.garrison, isEmpty);
      expect(midvale.recruitment, 0);
      final event = after.events.last as ProvinceRebelled;
      expect(event.time, at);
      expect(event.provinceId, 'C');
      expect(event.fromOwnerId, 'p1');
      expect(event.toOwnerId, isNull);
    });

    test('half the garrison flees to the nearest own city, beaten', () {
      final captured = withoutP2(captureC(game(), morale: 0));
      final state = captured.copyWith(
        provinces: {
          ...captured.provinces,
          'C': captured.provinces['C']!.copyWith(garrison: {'infantry': 501}),
        },
      );
      final after = rebel(state, map, dayWhen(state, 'C', rolled: true));
      final fled = after.armies.last;
      expect(after.armies, hasLength(state.armies.length + 1));
      expect(fled.id, 'army-${state.nextArmyNumber}');
      expect(after.nextArmyNumber, state.nextArmyNumber + 1);
      expect(fled.name, '2nd Army'); // Westmark already has a 1st
      expect(fled.ownerId, 'p1');
      expect(fled.units, {'infantry': 250}); // half, rounded down
      expect(fled.morale, fledMorale);
      expect(fled.provinceId, 'C');
      expect(fled.moving, isTrue);
      // Westmark (A) and Northwood (B) are both a day away: either will do.
      final to = destinationOf(fled, map);
      expect(to, anyOf('A', 'B'));
      final event = after.events.last as ProvinceRebelled;
      expect(event.fledMen, 250);
      expect(event.fledToId, to);
    });

    test('no own city to flee to: the whole garrison is lost', () {
      // Westmark holds only Midvale.
      final captured = withoutP2(captureC(game(), morale: 0));
      final state = captured.copyWith(
        armies: const [],
        provinces: {
          for (final MapEntry(key: id, value: p) in captured.provinces.entries)
            id: id == 'C'
                ? p.copyWith(garrison: {'infantry': 500})
                : ProvinceState(),
        },
      );
      final after = rebel(state, map, dayWhen(state, 'C', rolled: true));
      expect(after.armies, isEmpty);
      final event = after.events.last as ProvinceRebelled;
      expect(event.fledMen, 0);
      expect(event.fledToId, isNull);
    });

    test('a captured enemy city goes back to its previous owner', () {
      final start = withoutP2(game());
      final taken = captureIfFree(start, start.armies[0], 'D');
      final state = taken.copyWith(
        provinces: {
          ...taken.provinces,
          'D': taken.provinces['D']!.copyWith(morale: 0),
        },
      );
      final after = rebel(state, map, dayWhen(state, 'D', rolled: true));
      expect(after.provinces['D']!.ownerId, 'p2');
      expect(after.provinces['D']!.isHome, isTrue); // home again
    });

    test('an unlucky day: nothing happens', () {
      final state = withoutP2(captureC(game(), morale: 0));
      final after = rebel(state, map, dayWhen(state, 'C', rolled: false));
      expect(after.provinces['C']!.ownerId, 'p1');
      expect(after.events, state.events);
    });

    test('advance checks at story midnight', () {
      final state = withoutP2(captureC(game(), morale: 0));
      final at = dayWhen(state, 'C', rolled: true);
      // Half an hour before that midnight, then one hour on.
      final before = advance(
        state,
        map,
        at.difference(state.gameTime) - const Duration(minutes: 30),
      );
      expect(before.provinces['C']!.ownerId, 'p1', reason: 'not yet');
      final after = advance(
        before.copyWith(
          provinces: {
            ...before.provinces,
            'C': before.provinces['C']!.copyWith(morale: 0),
          },
        ),
        map,
        const Duration(hours: 1),
      );
      expect(after.provinces['C']!.ownerId, isNull);
      expect(after.events.last, isA<ProvinceRebelled>());
    });
  });
}
