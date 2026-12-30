import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game: Westmark (p1) owns A and B, Eastholm (p2) owns E and D,
  /// Midvale (C) is neutral. Each capital has a garrison and one army.
  /// Every owned city has a recruitment office, so all of them recruit.
  GameState game() {
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
      extraOwners: {'B': 'p1', 'D': 'p2'},
    );
    return state.copyWith(
      provinces: {
        ...state.provinces,
        for (final id in ['B', 'D'])
          id: state.provinces[id]!.copyWith(
            buildings: {Building.recruitmentOffice},
          ),
      },
    );
  }

  /// [state] with army [armyId] standing in [provinceId]'s city.
  GameState placed(GameState state, String armyId, String provinceId) =>
      state.copyWith(
        armies: [
          for (final a in state.armies)
            a.id == armyId ? a.enterCity(provinceId) : a,
        ],
      );

  /// [state] with one more army: [men] of [ownerId]'s, in [provinceId].
  GameState withArmy(
    GameState state,
    String id,
    String ownerId,
    int men,
    String provinceId, {
    double morale = 100,
  }) => state.copyWith(
    armies: [
      ...state.armies,
      Army(
        id: id,
        name: 'Test Army',
        ownerId: ownerId,
        units: {'infantry': men},
        provinceId: provinceId,
        morale: morale,
      ),
    ],
  );

  /// [state] with [men] in [provinceId]'s garrison.
  GameState withGarrison(GameState state, String provinceId, int men) =>
      state.copyWith(
        provinces: {
          ...state.provinces,
          provinceId: state.provinces[provinceId]!.copyWith(
            garrison: {'infantry': men},
          ),
        },
      );

  /// [state] with its battles started, then fought for one story hour.
  GameState fought(GameState state) => advance(
    advance(state, map, Duration.zero),
    map,
    const Duration(hours: 1),
  );

  Army army(GameState state, String id) =>
      state.armies.firstWhere((a) => a.id == id);

  /// Westmark's army sent to [destination], then advanced one story hour at
  /// a time until it stops in [stopsIn]'s city (at most 10 days).
  GameState sendWestUntil(GameState state, String destination, String stopsIn) {
    var next = orderMove(state, map, 'p1', 'army-1', destination);
    for (var h = 0; h < 240; h++) {
      next = advance(next, map, const Duration(hours: 1));
      final a = army(next, 'army-1');
      if (a.roadId == null && a.provinceId == stopsIn) return next;
    }
    fail('army-1 never stopped in $stopsIn');
  }

  group('battles start', () {
    test('an army reaching a garrisoned enemy city stops and fights', () {
      // Southfen (p2) has recruited a garrison long before the army arrives.
      final state = sendWestUntil(game(), 'D', 'D');
      expect(state.battles.map((b) => b.provinceId), ['D']);
    });

    test('an army passing through a defended city stops there, keeping its '
        'route', () {
      // Eastholm's army waits in Midvale, on Westmark's way to Eastholm.
      final state = sendWestUntil(placed(game(), 'army-2', 'C'), 'E', 'C');
      final a = army(state, 'army-1');
      expect(a.moving, isFalse);
      expect(a.path, ['r7']); // still on its way to Eastholm
      expect(state.provinces['C']!.ownerId, isNull); // not taken
      expect(state.battles.map((b) => b.provinceId), ['C']);
    });

    test('an undefended city is taken without a battle', () {
      final state = sendWestUntil(game(), 'C', 'C');
      expect(state.provinces['C']!.ownerId, 'p1');
      expect(state.battles, isEmpty);
    });

    test('enemy armies standing in the same city start a battle', () {
      final state = placed(placed(game(), 'army-1', 'C'), 'army-2', 'C');
      final after = startBattles(state);
      expect(after.battles, hasLength(1));
      final battle = after.battles.single;
      expect(battle.provinceId, 'C');
      expect(battle.startedAt, state.gameTime);
      expect(battle.nextStepAt, state.gameTime); // first step at once
      expect(startBattles(after).battles, hasLength(1)); // not started twice
    });

    test('a city holding only one side has no battle', () {
      // Each capital holds its own garrison and army: one side each.
      expect(startBattles(game()).battles, isEmpty);
    });
  });

  group('fighting', () {
    test('after an hour, both sides have lost men', () {
      final state = placed(placed(game(), 'army-1', 'C'), 'army-2', 'C');
      final after = fought(state);
      final lost1 = 10000 - troopCount(army(after, 'army-1').units);
      final lost2 = 10000 - troopCount(army(after, 'army-2').units);
      expect(lost1, greaterThan(0));
      expect(lost2, greaterThan(0));
      final battle = after.battles.single;
      expect(battle.nextStepAt, after.gameTime.add(battleStep)); // next hour
      expect(battle.lossesTotal, {'p1': lost1, 'p2': lost2});
    });

    test('over hours, the defender loses fewer men than an equal attacker', () {
      // Both armies in Northwood, Westmark's: Westmark gets the bonuses.
      var state = placed(placed(game(), 'army-1', 'B'), 'army-2', 'B');
      for (var h = 0; h < 12; h++) {
        state = fought(state);
      }
      final lost = state.battles.single.lossesTotal;
      expect(lost['p1'], lessThan(lost['p2']!));
    });

    test('losses are shared over a side\'s armies by their size', () {
      var state = placed(placed(game(), 'army-1', 'C'), 'army-2', 'C');
      state = withArmy(state, 'army-9', 'p1', 5000, 'C');
      final after = fought(state);
      final lostBig = 10000 - troopCount(army(after, 'army-1').units);
      final lostSmall = 5000 - troopCount(army(after, 'army-9').units);
      expect(lostSmall, greaterThan(0));
      expect(lostBig, closeTo(2 * lostSmall, 1));
    });

    test('a small garrison is wiped out and the battle ends', () {
      var state = withGarrison(game(), 'D', 50); // Southfen, Eastholm's
      state = placed(state, 'army-1', 'D');
      final after = fought(state);
      expect(after.battles, isEmpty);
      expect(after.provinces['D']!.ownerId, 'p1'); // its 50 men all fell
      final ended = after.events.whereType<BattleEnded>().single;
      expect(ended.losses['p2'], 50);
      expect(troopCount(army(after, 'army-1').units), lessThan(10000));
    });

    test('an army with no men left is gone', () {
      var state = placed(game(), 'army-1', 'C');
      state = withArmy(state, 'army-9', 'p2', 50, 'C');
      final after = fought(state);
      expect(after.armies.map((a) => a.id), isNot(contains('army-9')));
      expect(after.battles, isEmpty);
    });

    test("men fall gradually through the hour, not all at the hour's end", () {
      var state = placed(placed(game(), 'army-1', 'C'), 'army-2', 'C');
      state = advance(state, map, Duration.zero); // the hour is planned
      final planned = state.battles.single.plan['army-1']!.loss;
      final third = advance(state, map, const Duration(minutes: 20));
      final lostThird = 10000 - troopCount(army(third, 'army-1').units);
      expect(lostThird, (planned / 3).round());
      final hour = fought(state);
      expect(10000 - troopCount(army(hour, 'army-1').units), planned);
    });

    test('the same losses whatever the frame sizes', () {
      var state = placed(placed(game(), 'army-1', 'C'), 'army-2', 'C');
      state = advance(state, map, Duration.zero); // the battle starts
      final once = advance(state, map, const Duration(hours: 3));
      var minutes = state;
      for (var m = 0; m < 180; m++) {
        minutes = advance(minutes, map, const Duration(minutes: 1));
      }
      for (final id in ['army-1', 'army-2']) {
        expect(
          troopCount(army(minutes, id).units),
          troopCount(army(once, id).units),
        );
        expect(army(minutes, id).morale, closeTo(army(once, id).morale, 1e-9));
      }
    });

    test('an army joining mid-hour: the hour is planned again at once', () {
      var state = placed(placed(game(), 'army-1', 'C'), 'army-2', 'C');
      state = advance(state, map, const Duration(minutes: 30));
      state = withArmy(state, 'army-9', 'p1', 5000, 'C');
      state = advance(state, map, const Duration(minutes: 1));
      final battle = state.battles.single;
      expect(battle.plan.keys, containsAll(['army-1', 'army-2', 'army-9']));
      expect(battle.stepStartedAt, state.gameTime);
    });
  });

  group('morale', () {
    test('losing x % of its men costs 1.5 × x morale', () {
      final state = placed(placed(game(), 'army-1', 'C'), 'army-2', 'C');
      final a = army(fought(state), 'army-1');
      final lostPercent = (10000 - troopCount(a.units)) / 10000 * 100;
      expect(a.morale, closeTo(100 - 1.5 * lostPercent, 1e-9));
    });

    test('an army below 25 breaks and retreats to its nearest province', () {
      var state = placed(game(), 'army-1', 'C');
      state = withArmy(state, 'army-9', 'p2', 5000, 'C', morale: 20);
      final after = advance(state, map, Duration.zero);
      final broken = army(after, 'army-9');
      expect(broken.roadId, isNotNull); // left the city
      expect(broken.moving, isTrue);
      expect(after.provinces[destinationOf(broken, map)]!.ownerId, 'p2');
      expect(after.battles, isEmpty); // one side left
    });

    test('a broken army stopped by an enemy city fights to the end', () {
      // Westmark's, fleeing down r5, 1 km before Southfen.
      var state = withGarrison(game(), 'D', 5000);
      state = withArmy(state, 'army-9', 'p1', 2000, 'C', morale: 20);
      state = state.copyWith(
        armies: [
          for (final a in state.armies)
            a.id == 'army-9'
                ? a.startRoad('r5', const ['r8']).copyWith(progress: 14 / 15)
                : a,
        ],
      );
      state = advance(state, map, const Duration(hours: 2));
      expect(battleIn(state, 'D')!.corneredIds, ['army-9']);
      expect(army(state, 'army-9').roadId, isNull); // it doesn't go on
      while (battleIn(state, 'D') != null) {
        state = advance(state, map, const Duration(hours: 1));
      }
      expect(state.armies.where((a) => a.id == 'army-9'), isEmpty);
      expect(state.events.whereType<ArmyBroke>(), isEmpty);
    });

    test('an army with no province to retreat to surrenders', () {
      var state = placed(game(), 'army-1', 'C');
      // p3 owns no province at all.
      state = withArmy(state, 'army-9', 'p3', 5000, 'C', morale: 20);
      final after = advance(state, map, Duration.zero);
      expect(after.armies.map((a) => a.id), isNot(contains('army-9')));
      expect(after.battles, isEmpty);
    });

    test('surrendered men count in their side\'s losses', () {
      var state = placed(game(), 'army-1', 'C');
      state = withArmy(state, 'army-9', 'p3', 5000, 'C', morale: 20);
      state = withArmy(state, 'army-8', 'p3', 5000, 'C'); // keeps p3 fighting
      final after = fought(state);
      expect(after.battles.single.lossesTotal['p3'], greaterThan(5000));
    });

    test('10k against 10k: one side breaks within 4 days', () {
      var state = placed(placed(game(), 'army-1', 'C'), 'army-2', 'C');
      // The battle starts at the first advance, so test after each one.
      for (var h = 0; h < 4 * 24; h++) {
        state = fought(state);
        if (state.battles.isEmpty) break;
      }
      expect(state.battles, isEmpty);
      final onRoad = [
        for (final a in state.armies)
          if (a.roadId != null) a.id,
      ];
      expect(onRoad, hasLength(1)); // the loser, retreating
    });
  });

  test('battleSides: men, morale averaged by size, losses', () {
    // Southfen (Eastholm's): a 2,000-man garrison at morale 100, and
    // Eastholm's 1st Army moved in; Westmark attacks with two armies.
    var state = withGarrison(placed(game(), 'army-2', 'D'), 'D', 2000);
    state = placed(state, 'army-1', 'D');
    state = withArmy(state, 'army-9', 'p1', 5000, 'D', morale: 40);
    state = startBattles(state);
    final battle = state.battles.single;
    final withLosses = state.copyWith(
      battles: [
        battle.copyWith(lossesTotal: {'p1': 300}),
      ],
    );
    final sides = battleSides(withLosses, withLosses.battles.single);
    expect(sides, [
      (
        playerId: 'p2',
        men: 12000,
        guns: 0,
        morale: 100.0,
        lost: 0,
      ), // garrison first
      (playerId: 'p1', men: 15000, guns: 0, morale: 80.0, lost: 300),
    ]);
  });

  group('end of battle', () {
    /// [state] advanced hour by hour until no battle is left (at most 10
    /// days).
    GameState untilPeace(GameState state) {
      var next = state;
      for (var h = 0; h < 240; h++) {
        next = advance(next, map, const Duration(hours: 1));
        if (next.battles.isEmpty) return next;
      }
      fail('the battle never ended');
    }

    test('beating a garrison takes the city', () {
      final state = untilPeace(sendWestUntil(game(), 'D', 'D'));
      final southfen = state.provinces['D']!;
      expect(southfen.ownerId, 'p1');
      expect(southfen.previousOwnerId, 'p2');
      // Taken at capturedMorale, then drifting (see morale_test).
      expect(southfen.morale, closeTo(capturedMorale, 1));
    });

    test('an army halted on its way wins, takes the city and goes on', () {
      // A weak Eastholm army in Midvale, on Westmark's way to Eastholm.
      var state = withArmy(game(), 'army-9', 'p2', 5000, 'C', morale: 30);
      state = untilPeace(sendWestUntil(state, 'E', 'C'));
      final a = army(state, 'army-1');
      expect(state.provinces['C']!.ownerId, 'p1');
      expect(a.roadId, 'r7');
      expect(a.moving, isTrue);
      expect(destinationOf(a, map), 'E');
    });

    test('a garrison that holds keeps its city', () {
      var state = withGarrison(game(), 'D', 5000); // Southfen, Eastholm's
      state = withArmy(state, 'army-9', 'p1', 500, 'D');
      state = untilPeace(state);
      final left = army(state, 'army-9'); // broke and went home
      expect(left.roadId, isNotNull);
      expect(state.provinces['D']!.ownerId, 'p2');
    });

    test('pulling an army out of a battle costs morale', () {
      var state = placed(placed(game(), 'army-1', 'C'), 'army-2', 'C');
      state = advance(state, map, Duration.zero); // the battle starts
      final before = army(state, 'army-1').morale;
      final after = army(orderMove(state, map, 'p1', 'army-1', 'A'), 'army-1');
      expect(after.roadId, isNotNull);
      expect(after.morale, before - pullOutMorale);
    });

    test('an order outside any battle costs nothing', () {
      final state = orderMove(game(), map, 'p1', 'army-1', 'C');
      expect(army(state, 'army-1').morale, 100);
    });
  });

  group('battle records', () {
    /// Westmark's army against a 3,000-man Eastholm army in Midvale.
    GameState fight() {
      var state = placed(game(), 'army-1', 'C');
      return withArmy(state, 'army-9', 'p2', 3000, 'C');
    }

    test('each battle gets a number, its events carry it', () {
      final state = advance(fight(), map, Duration.zero);
      final battle = state.battles.single;
      expect(battle.number, 1);
      expect(state.nextBattleNumber, 2);
      expect(state.events.whereType<BattleStarted>().single.battleNumber, 1);
    });

    test('a row each hour: men, morale and losses per side', () {
      var state = advance(fight(), map, Duration.zero);
      state = advance(state, map, const Duration(hours: 3));
      final rows = state.battles.single.hours;
      expect(rows, hasLength(4)); // at 0h, 1h, 2h and 3h
      expect(
        rows.first.sides.map((s) => s.playerId),
        unorderedEquals(['p1', 'p2']),
      );
      final p2 = [
        for (final r in rows) r.sides.firstWhere((s) => s.playerId == 'p2'),
      ];
      expect(p2.first.men, 3000);
      expect(p2.first.lost, 0);
      expect(p2.last.men, lessThan(3000));
      expect(p2.last.lost, 3000 - p2.last.men);
    });

    test('an ended battle is kept, with a last row; the report finds it', () {
      var state = advance(fight(), map, Duration.zero);
      state = advance(state, map, const Duration(days: 5));
      expect(state.battles, isEmpty);
      final finished = state.finishedBattles.single;
      expect(finished.winnerId, 'p1');
      final last = finished.battle.hours.last;
      expect(last.time, finished.endedAt);
      expect(last.sides.firstWhere((s) => s.playerId == 'p2').men, 0);
      final report = battleReport(state, 1)!;
      expect(report.endedAt, finished.endedAt);
      expect(report.rows, same(finished.battle.hours));
      expect(state.events.whereType<BattleEnded>().single.battleNumber, 1);
    });

    test('a running battle: the report adds a row for now', () {
      var state = advance(fight(), map, Duration.zero);
      state = advance(state, map, const Duration(minutes: 90));
      final report = battleReport(state, 1)!;
      expect(report.endedAt, isNull);
      expect(report.rows.last.time, state.gameTime);
      expect(report.rows, hasLength(3)); // 0h, 1h, and now (1h30)
      expect(battleReport(state, 99), isNull);
    });

    test('two battles in one city get different numbers', () {
      var state = advance(fight(), map, Duration.zero);
      state = advance(state, map, const Duration(days: 5)); // the first ends
      state = withArmy(state, 'army-10', 'p2', 2000, 'C');
      state = advance(state, map, Duration.zero);
      expect(state.battles.single.number, 2);
      expect(state.finishedBattles.single.battle.number, 1);
    });
  });
}
