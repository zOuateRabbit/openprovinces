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

    test('why not: not yours, busy, built, too poor', () {
      final state = orderBuild(game(), 'p1', 'B', Building.fortress);
      expect(
        buildProblem(state, 'p1', 'E', Building.farm),
        'Not your province',
      );
      expect(buildProblem(state, 'p1', 'B', Building.farm), 'Already building');
      expect(
        buildProblem(state, 'p1', 'A', Building.recruitmentOffice),
        'Already built',
      );
      // 8.8k materials left, a market needs 10k.
      expect(
        buildProblem(state, 'p1', 'A', Building.market),
        'Not enough materials',
      );
      expect(
        () => orderBuild(state, 'p1', 'A', Building.market),
        throwsStateError,
      );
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
}
