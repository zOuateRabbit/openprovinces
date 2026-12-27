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
}
