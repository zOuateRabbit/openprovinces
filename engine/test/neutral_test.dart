import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// Westmark (p1) in A, Eastholm (p2) in E; every other city neutral with
  /// a garrison of [garrison] men; each 1st Army with [guns] guns.
  GameState game({int garrison = 1000, int guns = 0}) => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    cityGarrison: garrison,
    startingGuns: guns,
  );

  Army army1(GameState state) =>
      state.armies.firstWhere((a) => a.id == 'army-1');

  test('new game options: city garrisons, guns, a neutral militia', () {
    final state = game(guns: 5);
    expect(army1(state).guns, 5);
    expect(state.provinces['C']!.garrison, {'infantry': 1000});
    expect(state.provinces['A']!.garrison, {'infantry': 10000}); // capital
    expect(state.provinces['C']!.morale, neutralMorale);
    expect(state.provinces['A']!.morale, 100);
    // By default: no city garrison, no guns.
    final plain = game(garrison: 0);
    expect(plain.provinces['C']!.garrison, isEmpty);
    expect(army1(plain).guns, 0);
  });

  test('a neutral garrison defends: the army stops, a battle starts', () {
    var state = orderMove(game(), map, 'p1', 'army-1', 'C');
    state = advance(state, map, const Duration(hours: 20)); // there at 16h12
    expect(army1(state).provinceId, 'C');
    expect(army1(state).roadId, isNull);
    final battle = battleIn(state, 'C')!;
    expect(sidesIn(state, 'C'), {neutralSide, 'p1'});
    expect(
      state.events.whereType<BattleStarted>().single.playerIds,
      contains(neutralSide),
    );
    expect(battleSides(state, battle).first.playerId, neutralSide);
    expect(state.provinces['C']!.ownerId, isNull); // not taken yet
  });

  test('beaten, the neutral city is taken', () {
    var state = orderMove(game(), map, 'p1', 'army-1', 'C');
    state = advance(state, map, const Duration(days: 6));
    expect(state.battles, isEmpty);
    final finished = state.finishedBattles.single;
    expect(finished.winnerId, 'p1');
    expect(finished.battle.lossesTotal[neutralSide], 1000);
    expect(state.provinces['C']!.ownerId, 'p1');
  });

  test('a neutral garrison that holds keeps its city neutral', () {
    var state = game();
    // A 100-man army against 1000 neutrals.
    state = state.copyWith(
      armies: [
        for (final a in state.armies)
          a.id == 'army-1'
              ? a.copyWith(units: const {'infantry': 100}).enterCity('C')
              : a,
      ],
    );
    state = advance(state, map, const Duration(days: 4));
    expect(state.battles, isEmpty);
    expect(state.finishedBattles.single.winnerId, neutralSide);
    expect(state.provinces['C']!.ownerId, isNull);
  });

  test('bots weigh a neutral garrison with its bonus', () {
    final state = game();
    expect(
      defenceOf(state, map, 'C', 'p1'),
      closeTo(
        1000 * neutralMorale / 100 * cityDefenceBonus(state, map, 'C'),
        1e-9,
      ),
    );
  });
}
