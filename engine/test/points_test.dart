import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game as the app starts it.
  GameState game({VictoryRules rules = const VictoryRules()}) => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    extraOwners: {'B': 'p1', 'D': 'p2'},
    cityGarrison: 1000,
    startingGuns: 50,
    settings: MatchSettings(victory: rules),
  );

  GameState changed(
    GameState s,
    String city,
    ProvinceState Function(ProvinceState) change,
  ) =>
      s.copyWith(provinces: {...s.provinces, city: change(s.provinces[city]!)});

  /// [city] taken by p1, empty.
  GameState taken(GameState s, String city) =>
      changed(s, city, (_) => ProvinceState(ownerId: 'p1', morale: 100));

  test('what gives points', () {
    final points = pointsOf(game(), 'p1');
    expect(points.cities, 20);
    expect(points.capitals, 10);
    expect(points.buildings, 2); // the capital's recruitment office
    expect(points.men, 10.5); // 10k marching, 10k and 1k in garrisons
    expect(points.guns, 2.5);
    expect(points.total, 45);
    expect(pointsOf(game(), null).total, 10.5); // Midvale and its 1k men
  });

  test('the share counts the neutral cities, and grows with conquests', () {
    final start = game();
    expect(pointsShare(start, 'p1'), closeTo(4500 / 100.5, 1e-9));
    expect(pointsShare(start, 'p1'), pointsShare(start, 'p2'));
    final one = taken(start, 'C');
    final two = taken(one, 'D');
    expect(pointsShare(one, 'p1'), closeTo(55, 0.5));
    expect(pointsShare(two, 'p1'), closeTo(65, 0.5));
    // An enemy capital counts for who holds it.
    expect(pointsOf(taken(start, 'E'), 'p1').capitals, 20);
  });

  test('each level of a building counts, a damaged one not at all', () {
    final start = game();
    final farm = changed(
      start,
      'B',
      (p) => p.copyWith(levels: {Building.farm: 3}),
    );
    expect(pointsOf(farm, 'p1').buildings, 8);
    final hurt = changed(
      farm,
      'B',
      (p) => p.copyWith(damaged: {Building.farm}),
    );
    expect(pointsOf(hurt, 'p1').buildings, 2);
  });

  test('a share of the points, held for a day, wins the match', () {
    const rules = VictoryRules(allCapitals: false, pointsPercent: 60);
    final start = game(rules: rules);
    const points = VictoryCondition.pointsShare;
    expect(meets(start, 'p1', points), isFalse);
    final ahead = taken(taken(start, 'C'), 'D');
    expect(meets(ahead, 'p1', points), isTrue);
    // Not in a game without this condition.
    expect(meets(taken(taken(game(), 'C'), 'D'), 'p1', points), isFalse);

    final claimed = checkVictory(ahead, map);
    expect(claimed.claims.single.condition, points);
    expect(claimed.victory, isNull);
    final due = claimed.copyWith(gameTime: start.gameTime.add(victoryHold));
    final won = checkVictory(due, map).victory!;
    expect((won.winnerId, won.condition), ('p1', points));

    // Losing the cities before then stops it.
    final lost = start.copyWith(claims: claimed.claims);
    final stopped = checkVictory(lost, map);
    expect(stopped.claims, isEmpty);
    expect(stopped.events.last, isA<VictoryPrevented>());
  });
}
