import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();
  final start = DateTime.utc(1914, 6, 1);

  /// Westmark (p1) owns A (capital) and B (Northwood); Eastholm (p2) owns
  /// E. Stocks: 3 days of production (Westmark: 30.6k money, 28.8k
  /// materials).
  GameState game() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: start,
    extraOwners: {'B': 'p1'},
  );

  /// [state] with a working fortress in [id].
  GameState fortified(GameState state, String id) => state.copyWith(
    provinces: {
      ...state.provinces,
      id: state.provinces[id]!.copyWith(buildings: {Building.fortress}),
    },
  );

  test('capitals start with a recruitment office', () {
    expect(game().provinces['A']!.buildings, {Building.recruitmentOffice});
    expect(game().provinces['B']!.buildings, isEmpty);
  });

  group('orderBuild', () {
    test('pays at once; done after its build time', () {
      final state = orderBuild(game(), 'p1', 'B', Building.fortress);
      expect(state.stockOf('p1', Resource.money), closeTo(30600 - 5000, 1e-6));
      expect(
        state.stockOf('p1', Resource.materials),
        closeTo(28800 - 20000, 1e-6),
      );
      final c = state.provinces['B']!.construction!;
      expect(c.building, Building.fortress);
      expect(c.readyAt, start.add(const Duration(days: 2)));
      expect(c.repair, isFalse);
    });

    test('why not: not yours, built, ordered already', () {
      final state = orderBuild(game(), 'p1', 'B', Building.fortress);
      expect(
        buildProblem(state, 'p1', 'E', Building.farm),
        'Not your province',
      );
      expect(
        buildProblem(state, 'p1', 'A', Building.recruitmentOffice),
        'Already built',
      );
      expect(
        buildProblem(state, 'p1', 'B', Building.fortress),
        'Already ordered',
      );
      expect(
        () => orderBuild(state, 'p1', 'B', Building.fortress),
        throwsStateError,
      );
      // Busy, or too poor, is no reason: it is queued.
      expect(buildProblem(state, 'p1', 'B', Building.farm), isNull);
    });
  });

  group('queue', () {
    test('a busy city queues the order, unpaid until it starts', () {
      final first = orderBuild(game(), 'p1', 'B', Building.fortress);
      final money = first.stockOf('p1', Resource.money);
      final both = orderBuild(first, 'p1', 'B', Building.farm);
      expect(both.provinces['B']!.queue, [Building.farm]);
      expect(both.stockOf('p1', Resource.money), money); // not paid yet
      expect(buildProblem(both, 'p1', 'B', Building.farm), 'Already ordered');
    });

    test('the next one starts, and is paid, when the first is done', () {
      final both = orderBuild(
        orderBuild(game(), 'p1', 'B', Building.fortress),
        'p1',
        'B',
        Building.farm,
      );
      final done = advance(both, map, const Duration(days: 2));
      final b = done.provinces['B']!;
      expect(b.works(Building.fortress), isTrue);
      expect(b.construction?.building, Building.farm);
      expect(b.queue, isEmpty);
    });

    test('too poor: it waits for money, then starts', () {
      final poor = game().copyWith(
        stocks: {
          ...game().stocks,
          'p1': {
            Resource.money: 0,
            Resource.food: 50000,
            Resource.materials: 0,
          },
        },
      );
      final waiting = orderBuild(poor, 'p1', 'B', Building.recruitmentOffice);
      expect(waiting.provinces['B']!.construction, isNull);
      expect(waitsForMoney(waiting, 'B'), isTrue);
      // 5k money and 5k materials: about half a day of Westmark's output.
      final later = advance(waiting, map, const Duration(days: 1));
      expect(
        later.provinces['B']!.construction?.building,
        Building.recruitmentOffice,
      );
      expect(waitsForMoney(later, 'B'), isFalse);
    });

    test('cancel: out of the queue, nothing paid back', () {
      final both = orderBuild(
        orderBuild(game(), 'p1', 'B', Building.fortress),
        'p1',
        'B',
        Building.farm,
      );
      final money = both.stockOf('p1', Resource.money);
      final cancelled = cancelQueued(both, 'p1', 'B', 0);
      expect(cancelled.provinces['B']!.queue, isEmpty);
      expect(cancelled.stockOf('p1', Resource.money), money);
    });

    test('a capture loses the queue', () {
      final both = orderBuild(
        orderBuild(game(), 'p1', 'B', Building.fortress),
        'p1',
        'B',
        Building.farm,
      );
      final taken = both.provinces['B']!.takenBy(
        ownerId: 'p2',
        previousOwnerId: 'p1',
        morale: 40,
      );
      expect(taken.queue, isEmpty);
      expect(taken.construction, isNull);
    });
  });

  group('finishConstructions', () {
    test('advance finishes it on time, with an event', () {
      final ordered = orderBuild(game(), 'p1', 'B', Building.fortress);
      final early = advance(ordered, map, const Duration(hours: 47));
      expect(early.provinces['B']!.buildings, isEmpty);
      final done = advance(early, map, const Duration(hours: 1));
      expect(done.provinces['B']!.works(Building.fortress), isTrue);
      expect(done.provinces['B']!.construction, isNull);
      final event = done.events.whereType<BuildingFinished>().single;
      expect(event.time, start.add(const Duration(days: 2)));
      expect(event.building, Building.fortress);
      expect(event.repaired, isFalse);
    });
  });

  group('capture', () {
    /// Northwood fortified, then building a farm, then walked into by
    /// Eastholm's army (no garrison, no army there).
    GameState captured() {
      final state = orderBuild(
        fortified(game(), 'B'),
        'p1',
        'B',
        Building.farm,
      );
      final east = state.armies.firstWhere((a) => a.ownerId == 'p2');
      return captureIfFree(state, east.enterCity('B'), 'B');
    }

    test('damages its buildings, and the construction is lost', () {
      final northwood = captured().provinces['B']!;
      expect(northwood.ownerId, 'p2');
      expect(northwood.buildings, {Building.fortress});
      expect(northwood.damaged, {Building.fortress});
      expect(northwood.works(Building.fortress), isFalse);
      expect(northwood.construction, isNull);
    });

    test('a repair costs half, takes half the time', () {
      final state = captured();
      final money = state.stockOf('p2', Resource.money);
      final repairing = orderBuild(state, 'p2', 'B', Building.fortress);
      expect(
        repairing.stockOf('p2', Resource.money),
        closeTo(money - 2500, 1e-6),
      );
      final c = repairing.provinces['B']!.construction!;
      expect(c.repair, isTrue);
      expect(c.readyAt, state.gameTime.add(const Duration(days: 1)));
      final done = finishConstructions(repairing.copyWith(gameTime: c.readyAt));
      expect(done.provinces['B']!.works(Building.fortress), isTrue);
      expect(done.events.last, isA<BuildingFinished>());
      expect((done.events.last as BuildingFinished).repaired, isTrue);
    });
  });

  group('fortress', () {
    test('cityDefenceBonus: × 1.25, × 1.5 with a working fortress', () {
      expect(cityDefenceBonus(game(), map, 'A'), closeTo(1.25, 1e-9));
      final state = fortified(game(), 'A');
      expect(cityDefenceBonus(state, map, 'A'), closeTo(1.5, 1e-9));
      final damaged = state.copyWith(
        provinces: {
          ...state.provinces,
          'A': state.provinces['A']!.copyWith(damaged: {Building.fortress}),
        },
      );
      expect(cityDefenceBonus(damaged, map, 'A'), closeTo(1.25, 1e-9));
    });

    test('bots count it', () {
      // Westmark: 10k garrison + 10k army, × 1.5.
      final state = fortified(game(), 'A');
      expect(defenceOf(state, map, 'A', 'p2'), closeTo(30000, 1e-6));
    });
  });

  group('rush', () {
    /// B building a fortress (2 days, 5k money), a day in: half done.
    GameState halfway() => advance(
      orderBuild(game(), 'p1', 'B', Building.fortress),
      map,
      const Duration(days: 1),
    );

    test('progress: 0 at the order, 0.5 halfway, null when idle', () {
      final ordered = orderBuild(game(), 'p1', 'B', Building.fortress);
      expect(constructionProgress(ordered, 'B'), 0);
      expect(constructionProgress(halfway(), 'B'), closeTo(0.5, 1e-9));
      expect(constructionProgress(game(), 'B'), isNull);
    });

    test('the price: 2 × money × the share of time cut', () {
      final state = halfway();
      // 2 × 5k × 0.5 left = 5k to finish; half of that to speed up.
      expect(rushCost(state, 'B', Rush.finish), closeTo(5000, 1e-6));
      expect(rushCost(state, 'B', Rush.speedUp), closeTo(2500, 1e-6));
    });

    test('speed up: pays, and halves the time left', () {
      final state = halfway();
      final money = state.stockOf('p1', Resource.money);
      final next = orderRush(state, 'p1', 'B', Rush.speedUp);
      expect(next.stockOf('p1', Resource.money), closeTo(money - 2500, 1e-6));
      expect(
        next.provinces['B']!.construction!.readyAt,
        state.gameTime.add(const Duration(hours: 12)),
      );
      expect(constructionProgress(next, 'B'), closeTo(0.75, 1e-9));
    });

    test('finish now: built at once, with its event', () {
      final state = halfway();
      final next = orderRush(state, 'p1', 'B', Rush.finish);
      final b = next.provinces['B']!;
      expect(b.construction, isNull);
      expect(b.works(Building.fortress), isTrue);
      final e = next.events.last as BuildingFinished;
      expect(e.building, Building.fortress);
      expect(e.time, state.gameTime);
    });

    test('why not: not yours, not building, too poor', () {
      final state = halfway();
      expect(rushProblem(state, 'p2', 'B', Rush.finish), 'Not your province');
      expect(rushProblem(state, 'p1', 'A', Rush.finish), 'Not building');
      final poor = state.copyWith(
        stocks: {
          ...state.stocks,
          'p1': {...state.stocks['p1']!, Resource.money: 100},
        },
      );
      expect(rushProblem(poor, 'p1', 'B', Rush.finish), 'Not enough money');
      expect(() => orderRush(poor, 'p1', 'B', Rush.finish), throwsStateError);
    });
  });

  group('levels', () {
    /// [state] with [levels] standing in [id].
    GameState withLevels(
      GameState state,
      String id,
      Map<Building, int> levels,
    ) => state.copyWith(
      provinces: {
        ...state.provinces,
        id: state.provinces[id]!.copyWith(levels: levels),
      },
    );

    test('level 2 costs and takes twice level 1, then stands', () {
      final state = withLevels(game(), 'B', {Building.farm: 1});
      expect(costOf(state, 'B', Building.farm), {
        Resource.money: 20000.0,
        Resource.materials: 10000.0,
      });
      expect(timeOf(state, 'B', Building.farm), const Duration(days: 2));

      final ordered = orderBuild(state, 'p1', 'B', Building.farm);
      final c = ordered.provinces['B']!.construction!;
      expect(c.level, 2);
      final done = finishConstructions(ordered.copyWith(gameTime: c.readyAt));
      expect(done.provinces['B']!.levelOf(Building.farm), 2);
    });

    test('up to level 3; the recruitment office has only one', () {
      final state = withLevels(game(), 'B', {
        Building.farm: 3,
        Building.market: 2,
      });
      expect(buildProblem(state, 'p1', 'B', Building.farm), 'At its top level');
      expect(buildProblem(state, 'p1', 'B', Building.market), isNull);
      expect(
        buildProblem(game(), 'p1', 'A', Building.recruitmentOffice),
        'Already built',
      );
    });

    test('each level adds half the bonus of the one before', () {
      ProvinceState farm(int level) =>
          ProvinceState(ownerId: 'p1', levels: {Building.farm: level});
      expect(buildingFactor(farm(1), Building.farm, 1.5), closeTo(1.5, 1e-9));
      expect(buildingFactor(farm(2), Building.farm, 1.5), closeTo(1.75, 1e-9));
      expect(buildingFactor(farm(3), Building.farm, 1.5), closeTo(1.875, 1e-9));
      expect(buildingFactor(farm(3), Building.market, 1.5), 1);

      final fort = withLevels(game(), 'A', {Building.fortress: 3});
      expect(cityDefenceBonus(fort, map, 'A'), closeTo(1.25 * 1.35, 1e-9));

      final none = productionPerDay(game(), map, 'B')[Resource.food]!;
      final two = productionPerDay(
        withLevels(game(), 'B', {Building.farm: 2}),
        map,
        'B',
      )[Resource.food]!;
      expect(two, closeTo(none * 1.75, 1e-6));
    });

    test('a capture damages every level; a repair costs half of all', () {
      final state = withLevels(game(), 'B', {Building.farm: 2});
      final east = state.armies.firstWhere((a) => a.ownerId == 'p2');
      final taken = captureIfFree(state, east.enterCity('B'), 'B');
      final northwood = taken.provinces['B']!;
      expect(northwood.levelOf(Building.farm), 2);
      expect(northwood.works(Building.farm), isFalse);
      // Half of 10k + 20k money, 5k + 10k materials, 1 + 2 days.
      expect(costOf(taken, 'B', Building.farm), {
        Resource.money: 15000.0,
        Resource.materials: 7500.0,
      });
      expect(
        timeOf(taken, 'B', Building.farm),
        const Duration(days: 1, hours: 12),
      );
    });
  });
}
