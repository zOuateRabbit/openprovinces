import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// Westmark holding everything, with only [armies].
  GameState game(List<Army> armies) =>
      allWestmark(map).copyWith(armies: armies);

  Army inCity(
    String id,
    int men, {
    String owner = 'p1',
    String city = 'C',
    double morale = 100,
    int guns = 0,
    double gunWear = 0,
    int? targetMen,
    int? targetGuns,
  }) => Army(
    id: id,
    name: 'Army $id',
    ownerId: owner,
    units: {'infantry': men},
    provinceId: city,
    morale: morale,
    guns: guns,
    gunWear: gunWear,
    targetMen: targetMen,
    targetGuns: targetGuns,
  );

  /// Stopped (or [moving]) on r7 (15 km), [km] from Midvale; [fromE]: having
  /// come from Eastholm.
  Army onRoad(
    String id,
    int men,
    double km, {
    bool moving = false,
    bool fromE = false,
    double dugIn = 0,
  }) => inCity(id, men, city: fromE ? 'E' : 'C').copyWith(
    roadId: 'r7',
    progress: fromE ? 1 - km / 15 : km / 15,
    moving: moving,
    dugIn: dugIn,
  );

  GameState merge(GameState state, List<String> ids) =>
      mergeArmies(state, map, 'p1', ids);

  test('the biggest takes in the others: men, guns, morale by men', () {
    final state = merge(
      game([
        inCity('a', 2000, morale: 40, guns: 4),
        inCity('b', 6000, morale: 80, guns: 10),
        inCity('c', 500), // not asked to
      ]),
      ['a', 'b'],
    );
    expect(state.armies.map((a) => a.id), ['b', 'c']);
    final b = state.armies.first;
    expect(b.name, 'Army b');
    expect(b.units, {'infantry': 8000});
    expect(b.guns, 14);
    expect(b.morale, closeTo(70, 1e-9));
  });

  test('targets add up; without one, an army counts for its men', () {
    Army merged(int? a, int? b) => mergedArmy([
      inCity('a', 2000, targetMen: a, targetGuns: a == null ? null : 5),
      inCity('b', 3000, targetMen: b, guns: 2),
    ]);
    expect(merged(4000, 5000).targetMen, 9000);
    expect(merged(4000, null).targetMen, 7000);
    expect(merged(4000, null).targetGuns, 7);
    expect(merged(null, null).targetMen, isNull);
    expect(merged(null, null).targetGuns, isNull);
  });

  test('parts of guns lost add up to a whole one', () {
    final army = mergedArmy([
      inCity('a', 1000, guns: 3, gunWear: 0.7),
      inCity('b', 1000, guns: 3, gunWear: 0.5),
    ]);
    expect(army.guns, 5);
    expect(army.gunWear, closeTo(0.2, 1e-9));
  });

  test('on a road: stopped within 1 km, whichever way they came', () {
    final state = merge(
      game([
        onRoad('a', 3000, 5, dugIn: 1),
        onRoad('b', 1000, 5.9, fromE: true),
      ]),
      ['a', 'b'],
    );
    final a = state.armies.single;
    expect(a.progress * 15, closeTo(5, 1e-9)); // where the biggest stood
    expect(a.dugIn, closeTo(0.75, 1e-9)); // the newcomers aren't dug in
    expect(
      () => merge(game([onRoad('a', 3000, 5), onRoad('b', 1000, 6.5)]), [
        'a',
        'b',
      ]),
      throwsStateError,
    );
  });

  test('not from different places, on the march, or alone', () {
    void refused(List<Army> armies) => expect(
      () => merge(game(armies), [for (final a in armies) a.id]),
      throwsStateError,
    );
    refused([inCity('a', 1000), inCity('b', 1000, city: 'B')]);
    refused([inCity('a', 1000), onRoad('b', 1000, 0.1)]);
    refused([onRoad('a', 1000, 5), onRoad('b', 1000, 5, moving: true)]);
    refused([inCity('a', 1000)]);
  });

  test('not another player\'s, nor one that doesn\'t exist', () {
    final state = game([inCity('a', 1000), inCity('b', 1000, owner: 'p2')]);
    expect(() => merge(state, ['a', 'b']), throwsStateError);
    expect(() => merge(state, ['a', 'x']), throwsArgumentError);
  });

  test('not during a battle', () {
    final state = startBattles(
      game([
        inCity('a', 1000),
        inCity('b', 1000),
        inCity('e', 1000, owner: 'p2'),
      ]),
    );
    expect(state.battles, isNotEmpty);
    expect(() => merge(state, ['a', 'b']), throwsStateError);
  });

  group('splitArmy', () {
    test('a new army in the same place; targets shared; merges back', () {
      final start = game([
        onRoad('a', 10000, 5, dugIn: 0.5)
            .copyWith(morale: 60, guns: 10, gunWear: 0.4)
            .withTarget(12000)
            .withGunTarget(20),
      ]);
      final state = splitArmy(start, 'p1', 'a', men: 2500, guns: 4);
      final [a, b] = state.armies;
      expect(troopCount(a.units), 7500);
      expect(troopCount(b.units), 2500);
      expect((a.guns, b.guns), (6, 4));
      expect((a.gunWear, b.gunWear), (0.4, 0.0));
      expect((a.targetMen, b.targetMen), (9000, 3000));
      expect((a.targetGuns, b.targetGuns), (12, 8));
      expect((b.morale, b.dugIn), (60, 0.5));
      expect((b.roadId, b.progress), (a.roadId, a.progress));
      expect(b.name, '1st Army');
      expect(b.id, 'army-${start.nextArmyNumber}');
      expect(state.nextArmyNumber, start.nextArmyNumber + 1);

      final back = merge(state, ['a', b.id]).armies.single;
      expect(troopCount(back.units), 10000);
      expect((back.guns, back.targetMen, back.targetGuns), (10, 12000, 20));
      expect(back.morale, closeTo(60, 1e-9));
    });

    test('no targets: neither has any; all the guns may leave', () {
      final state = splitArmy(
        game([inCity('a', 1000, guns: 3, gunWear: 0.2)]),
        'p1',
        'a',
        men: 100,
        guns: 3,
      );
      final [a, b] = state.armies;
      expect((a.targetMen, b.targetMen), (null, null));
      expect((a.guns, a.gunWear), (0, 0.0));
      expect((b.guns, b.gunWear), (3, 0.2));
    });

    test('not all its men, too many guns, on the march or fighting', () {
      void refused(GameState state, {int men = 500, int guns = 0}) => expect(
        () => splitArmy(state, 'p1', 'a', men: men, guns: guns),
        throwsStateError,
      );
      final standing = game([inCity('a', 1000, guns: 1)]);
      refused(standing, men: 1000);
      refused(standing, men: 0);
      refused(standing, guns: 2);
      refused(game([onRoad('a', 1000, 5, moving: true)]));
      refused(
        startBattles(game([inCity('a', 1000), inCity('e', 1000, owner: 'p2')])),
      );
      expect(() => splitArmy(standing, 'p2', 'a', men: 500), throwsStateError);
    });
  });

  test('guns ordered to bombard one of them aim at the merged one', () {
    final gunner = inCity(
      'e',
      1000,
      owner: 'p2',
      city: 'E',
    ).withBombard(const BombardTarget(armyId: 'b', provinceId: 'C'));
    final state = merge(game([inCity('a', 3000), inCity('b', 1000), gunner]), [
      'a',
      'b',
    ]);
    expect(state.armies.last.bombard!.armyId, 'a');
  });
}
