import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// Westmark (p1) owns A (plains, base 500, capital) and B (forest, 300);
  /// Eastholm (p2) owns E; the rest is neutral.
  GameState game({Map<String, String> extra = const {'B': 'p1'}}) => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    extraOwners: extra,
  );

  group('productionPerDay', () {
    test("own capital: its terrain's mix × base × 3", () {
      expect(productionPerDay(game(), map, 'A'), {
        Resource.food: 18000, // 12 × 500 × 3
        Resource.materials: 6000,
        Resource.money: 9000,
      });
    });

    test('a forest province: more materials than food', () {
      expect(productionPerDay(game(), map, 'B'), {
        Resource.food: 1800,
        Resource.materials: 3600,
        Resource.money: 1200,
      });
    });

    test('neutral: nothing', () {
      final c = productionPerDay(game(), map, 'C');
      expect(c.values, everyElement(0));
    });

    test('low morale and occupation lower it, like recruitment', () {
      final start = game();
      final state = start.copyWith(
        provinces: {
          ...start.provinces,
          'B': start.provinces['B']!.copyWith(morale: 50),
        },
        // Eastholm's army stands in Northwood.
        armies: [start.armies[0], start.armies[1].enterCity('B')],
      );
      // 1,800 × 50 % × 0.25.
      expect(productionPerDay(state, map, 'B')[Resource.food], 225);
    });
  });

  test('nationalProductionPerDay: all provinces together', () {
    expect(nationalProductionPerDay(game(), map, 'p1'), {
      Resource.money: 10200,
      Resource.food: 19800,
      Resource.materials: 9600,
    });
  });

  group('produce', () {
    test('a stock grows continuously', () {
      final start = game().stockOf('p1', Resource.food);
      final state = produce(game(), map, const Duration(hours: 12));
      expect(state.stockOf('p1', Resource.food), closeTo(start + 9900, 1e-9));
      final again = produce(state, map, const Duration(hours: 12));
      expect(again.stockOf('p1', Resource.food), closeTo(start + 19800, 1e-9));
    });

    test('a new game starts with 3 days of production', () {
      final state = game();
      expect(state.stockOf('p1', Resource.food), 59400); // 3 × 19,800
      expect(state.stockOf('p2', Resource.money), 27000); // 3 × 9,000
    });

    test('advance produces too', () {
      // Westmark holds only its capital, far from any enemy army.
      final start = game(extra: const {});
      final state = advance(start, map, const Duration(days: 1));
      expect(
        state.stockOf('p1', Resource.food) - start.stockOf('p1', Resource.food),
        closeTo(18000 - 10000, 1e-6), // its 10k army ate the rest
      );
    });
  });
}
