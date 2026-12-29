import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// Westmark (p1) in A, Eastholm (p2) in E, with [materials] in
  /// Westmark's stock. Its 1st Army has 50 guns.
  GameState game({required double materials}) {
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
      cityGarrison: 1000,
    );
    return state.copyWith(
      armies: [
        for (final a in state.armies)
          a.id == 'army-1' ? a.copyWith(guns: 50) : a,
      ],
      stocks: {
        ...state.stocks,
        'p1': {...state.stocks['p1']!, Resource.materials: materials},
      },
    );
  }

  // 50 guns × 100 materials a day, for one hour.
  const hour = 50 * 100 / 24;

  test('payShells: pays what the stock has, and the share paid', () {
    final (full, all) = payShells(
      game(materials: 1000),
      'p1',
      50,
      const Duration(hours: 1),
    );
    expect(all, 1);
    expect(full.stockOf('p1', Resource.materials), closeTo(1000 - hour, 1e-9));
    final (short, half) = payShells(
      game(materials: hour / 2),
      'p1',
      50,
      const Duration(hours: 1),
    );
    expect(half, closeTo(0.5, 1e-9));
    expect(short.stockOf('p1', Resource.materials), 0);
    // A neutral side has no stock: its guns fire free.
    final (_, free) = payShells(
      game(materials: 0),
      neutralSide,
      50,
      const Duration(hours: 1),
    );
    expect(free, 1);
  });

  group('a barrage', () {
    /// [state] with Westmark's 1st Army on the A–C road, 7 km from A,
    /// firing at will at Midvale's neutral garrison (8 km away).
    GameState onRoad(GameState state) => state.copyWith(
      armies: [
        for (final a in state.armies)
          a.id == 'army-1'
              ? a
                    .startRoad('r2', const [])
                    .copyWith(
                      progress: 7 / 15,
                      moving: false,
                      fireMode: FireMode.atWill,
                    )
              : a,
      ],
    );

    /// The men its first hour of fire kills, with the fraction carried.
    double kills(GameState state) {
      final b = barrageOf(fireGuns(state, map), 'army-1')!;
      return b.loss + b.carry;
    }

    test('pays its hour of shells, and kills at the share paid', () {
      final full = onRoad(game(materials: 1000));
      expect(
        fireGuns(full, map).stockOf('p1', Resource.materials),
        closeTo(1000 - hour, 1e-9),
      );
      final all = kills(full);
      expect(all, greaterThan(0));
      expect(kills(onRoad(game(materials: hour / 2))), closeTo(all / 2, 1e-9));
      expect(kills(onRoad(game(materials: 0))), 0);
    });

    test('it keeps the share paid; the nation sees its shells now', () {
      final full = fireGuns(onRoad(game(materials: 1000)), map);
      expect(shellShare(full, 'p1'), 1);
      expect(shellsPerDayNow(full, 'p1'), 5000); // 50 guns × 100
      final half = fireGuns(onRoad(game(materials: hour / 2)), map);
      expect(barrageOf(half, 'army-1')!.shells, closeTo(0.5, 1e-9));
      expect(shellShare(half, 'p1'), closeTo(0.5, 1e-9));
      // Eastholm fires nothing.
      expect(shellShare(half, 'p2'), isNull);
      expect(shellsPerDayNow(half, 'p2'), 0);
    });
  });

  group('a battle', () {
    /// [state] with Westmark's 1st Army against a 3,000-man Eastholm army
    /// in Midvale (its garrison gone), its first hour planned.
    GameState fight(GameState state) {
      final start = state.copyWith(
        provinces: {
          ...state.provinces,
          'C': state.provinces['C']!.copyWith(garrison: const {}),
        },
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
      return fightBattles(startBattles(start), map);
    }

    /// The men the hour's plan takes, both sides together (Eastholm has no
    /// guns: only Westmark's guns change it).
    int planned(GameState state) =>
        state.battles.single.plan.values.fold(0, (n, p) => n + p.loss);

    test('each side pays its hour of shells; short, its guns count less', () {
      final full = fight(game(materials: 1000));
      expect(
        full.stockOf('p1', Resource.materials),
        closeTo(1000 - hour, 1e-9),
      );
      final half = fight(game(materials: hour / 2));
      expect(half.stockOf('p1', Resource.materials), 0);
      final none = fight(game(materials: 0));
      expect(planned(half), greaterThan(planned(none)));
      expect(planned(full), greaterThan(planned(half)));
      // The share each side paid, kept for the hour.
      expect(half.battles.single.shells['p1'], closeTo(0.5, 1e-9));
      expect(shellShare(half, 'p1'), closeTo(0.5, 1e-9));
      expect(shellShare(full, 'p1'), 1);
      expect(shellsPerDayNow(full, 'p1'), 5000);
      expect(shellShare(full, 'p2'), isNull); // no guns
    });
  });
}
