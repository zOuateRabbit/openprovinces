import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// Westmark (p1) and Eastholm (p2), each with a 10k army, and [food] in
  /// Westmark's stock.
  GameState game({required double food}) {
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
    );
    return state.copyWith(
      stocks: {
        ...state.stocks,
        'p1': {...state.stocks['p1']!, Resource.food: food},
      },
    );
  }

  Army westArmy(GameState state) =>
      state.armies.firstWhere((a) => a.ownerId == 'p1');

  test('foodUpkeepPerDay: 1 food per man in an army', () {
    expect(foodUpkeepPerDay(game(food: 0), 'p1'), 10000);
  });

  test('armies eat from the stock; fed, they keep their morale', () {
    final after = feedArmies(game(food: 8000), const Duration(hours: 12));
    expect(after.stockOf('p1', Resource.food), closeTo(3000, 1e-9));
    expect(westArmy(after).morale, 100);
  });

  test('with no food: −10 morale a day', () {
    final after = feedArmies(game(food: 0), const Duration(days: 1));
    expect(after.stockOf('p1', Resource.food), 0);
    expect(westArmy(after).morale, closeTo(90, 1e-9));
  });

  test('half the food missing: −5 a day, and the stock runs out', () {
    final after = feedArmies(game(food: 5000), const Duration(days: 1));
    expect(after.stockOf('p1', Resource.food), 0);
    expect(westArmy(after).morale, closeTo(95, 1e-9));
  });

  test("one nation's hunger doesn't touch another's armies", () {
    final after = feedArmies(game(food: 0), const Duration(days: 1));
    expect(after.armies.firstWhere((a) => a.ownerId == 'p2').morale, 100);
  });

  test('advance feeds armies after producing', () {
    // Westmark makes 18k food a day: its 10k army is fed.
    final start = game(food: 0);
    final after = advance(start, map, const Duration(days: 1));
    expect(after.stockOf('p1', Resource.food), closeTo(8000, 1e-6));
    expect(westArmy(after).morale, 100);
  });

  group('buildings and guns', () {
    /// [game] with a level [factory] factory in Westmark's capital A (it
    /// has its recruitment office), [money] and [materials] in stock, and
    /// [guns] in its army and in A.
    GameState built({
      int factory = 2,
      double money = 10000,
      double materials = 10000,
      int guns = 0,
    }) {
      final state = game(food: 0);
      return state.copyWith(
        provinces: {
          ...state.provinces,
          'A': state.provinces['A']!.copyWith(
            levels: {
              ...state.provinces['A']!.levels,
              if (factory > 0) Building.factory: factory,
            },
            guns: guns,
          ),
        },
        armies: [
          for (final a in state.armies)
            a.ownerId == 'p1' ? a.copyWith(guns: guns) : a,
        ],
        stocks: {
          ...state.stocks,
          'p1': {
            Resource.food: 0,
            Resource.money: money,
            Resource.materials: materials,
          },
        },
      );
    }

    test('buildings cost 1 % of every level a day; damaged ones nothing', () {
      // The office (5k / 5k) and a level 2 factory (20k + 40k each).
      expect(buildingsUpkeepPerDay(built(), 'p1'), {
        Resource.money: closeTo(650, 1e-9),
        Resource.materials: closeTo(650, 1e-9),
      });
      final damaged = built().copyWith(
        provinces: {
          ...built().provinces,
          'A': built().provinces['A']!.copyWith(damaged: {Building.factory}),
        },
      );
      expect(buildingsUpkeepPerDay(damaged, 'p1')[Resource.money], 50);
    });

    test('guns cost 20 money a day, in armies and in cities', () {
      expect(gunsUpkeepPerDay(built(guns: 3), 'p1'), 120); // 3 + 3
    });

    test('a nation that can pay: its stock pays, its buildings work', () {
      final after = payUpkeep(built(guns: 5), const Duration(days: 1));
      // 650 for the buildings, 200 for the 10 guns.
      expect(after.stockOf('p1', Resource.money), closeTo(10000 - 850, 1e-9));
      expect(after.stockOf('p1', Resource.materials), closeTo(9350, 1e-9));
      expect(after.provinces['A']!.works(Building.factory), isTrue);
    });

    test("can't pay: none of its buildings work, until it can", () {
      final short = payUpkeep(
        built(materials: 100, guns: 5),
        const Duration(days: 1),
      );
      // The buildings take nothing; the guns still take their money.
      expect(short.stockOf('p1', Resource.materials), 100);
      expect(short.stockOf('p1', Resource.money), closeTo(9800, 1e-9));
      final capital = short.provinces['A']!;
      expect(capital.unpaid, isTrue);
      expect(capital.works(Building.factory), isFalse);
      expect(capital.works(Building.recruitmentOffice), isFalse);
      expect(recruitsPerDay(short, map, 'A'), 0);
      // Another nation's buildings still work.
      expect(short.provinces['E']!.works(Building.recruitmentOffice), isTrue);
      expect(buildingsUnpaid(short, 'p1'), isTrue);
      final stopped = short.events.whereType<BuildingsStopped>().single;
      expect((stopped.playerId, stopped.provinceId), ('p1', 'A'));

      // Materials again: it pays, and they work.
      final refilled = short.copyWith(
        stocks: {
          ...short.stocks,
          'p1': {...short.stocks['p1']!, Resource.materials: 1000},
        },
      );
      final paid = payUpkeep(refilled, const Duration(hours: 12));
      expect(paid.provinces['A']!.works(Building.factory), isTrue);
      expect(paid.stockOf('p1', Resource.materials), closeTo(675, 1e-9));
      expect(paid.events.whereType<BuildingsRestarted>().single.playerId, 'p1');
      // Still paid: no new event.
      final again = payUpkeep(paid, const Duration(hours: 1));
      expect(again.events.length, paid.events.length);
    });

    test('unpaid at its top level, it still is at its top level', () {
      final short = payUpkeep(
        built(factory: 3, materials: 100),
        const Duration(days: 1),
      );
      expect(short.provinces['A']!.works(Building.factory), isFalse);
      expect(
        buildProblem(short, 'p1', 'A', Building.factory),
        'At its top level',
      );
    });

    test('guns short of money: the stock just stays at 0', () {
      final after = payUpkeep(
        built(factory: 0, money: 100, guns: 5),
        const Duration(days: 1),
      );
      // The office's 50 first, then the guns take the 50 left of 200.
      expect(after.stockOf('p1', Resource.money), 0);
      expect(after.provinces['A']!.works(Building.recruitmentOffice), isTrue);
    });
  });
}
