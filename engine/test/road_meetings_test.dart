import 'dart:convert';

import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();
  final r7 = map.road('r7'); // Midvale (C) to Eastholm (E), straight

  /// A new game with only the armies given: Westmark (p1) owns A and B,
  /// Eastholm (p2) owns E and D.
  GameState game(List<Army> armies) => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    extraOwners: {'B': 'p1', 'D': 'p2'},
  ).copyWith(armies: armies);

  /// An army of [ownerId]'s on r7, [progress] of the way from [from].
  Army onR7(
    String id,
    String ownerId,
    String from, {
    double progress = 0,
    int men = 10000,
    double morale = 100,
    bool moving = true,
  }) => Army(
    id: id,
    name: 'Army $id',
    ownerId: ownerId,
    units: {'infantry': men},
    provinceId: from,
    roadId: 'r7',
    progress: progress,
    moving: moving,
  ).copyWith(morale: morale);

  Army army(GameState state, String id) =>
      state.armies.firstWhere((a) => a.id == id);

  /// Where [a] is on r7, in km from Midvale.
  double km(Army a) => a.provinceId == 'C'
      ? a.progress * r7.length
      : (1 - a.progress) * r7.length;

  /// [state] advanced [hours] story hours, one at a time.
  GameState hours(GameState state, int hours) {
    var next = state;
    for (var h = 0; h < hours; h++) {
      next = advance(next, map, const Duration(hours: 1));
    }
    return next;
  }

  test('reach grows slowly with size', () {
    expect(roadReachKm(0), 0.5);
    expect(roadReachKm(1000), closeTo(0.801, 0.001));
    expect(roadReachKm(10000), closeTo(1.541, 0.001));
    expect(roadReachKm(100000), closeTo(2.504, 0.001));
  });

  group('meeting', () {
    // Westmark marching from Midvale, Eastholm from Eastholm: head on.
    final headOn = [onR7('w', 'p1', 'C'), onR7('e', 'p2', 'E')];

    test('head on: they stop within reach, at the exact moment', () {
      final state = hours(game(headOn), 24);
      final battle = state.battles.single;
      expect(battle.roadId, 'r7');
      // Westmark at 20 km a day (Midvale's half is neutral), Eastholm at 25
      // on its own half, until the gap is down to both reaches.
      final reach = 2 * roadReachKm(10000);
      final days = (r7.length - reach) / 45;
      final expected = DateTime.utc(1914, 6, 1).add(
        Duration(microseconds: (days * Duration.microsecondsPerDay).round()),
      );
      expect(battle.startedAt, expected);
      final w = army(state, 'w');
      final e = army(state, 'e');
      expect(w.moving, isFalse);
      expect(e.moving, isFalse);
      expect(km(e) - km(w), closeTo(reach, 1e-6));
      // Halfway between them.
      expect(battle.atKm, closeTo(days * 20 + reach / 2, 1e-6));
      expect(battle.armyIds, ['w', 'e']);
      expect(battle.haltedIds, ['w', 'e']);
      expect(battleOf(state, w), battle);
      expect(battleIn(state, 'C'), isNull); // not a city battle
    });

    test('the moment is exact when a speed changes on the way', () {
      // Westmark holds r7's first 5 km, Eastholm the rest.
      final state = game(headOn).copyWith(
        roads: {
          'r7': const [RoadStretch('p1', 5), RoadStretch('p2', 15)],
        },
      );
      final met = meetOnRoads(state, map, const Duration(days: 1));
      // After 0.2 days at 25 km a day each, they are 5 km apart; then
      // Westmark goes on at 20 on Eastholm's stretch.
      final reach = 2 * roadReachKm(10000);
      final days = 0.2 + (5 - reach) / 45;
      expect(
        met.battles.single.startedAt.difference(state.gameTime).inMicroseconds,
        closeTo(days * Duration.microsecondsPerDay, 1),
      );
      expect(km(army(met, 'w')), closeTo(5 + (days - 0.2) * 20, 1e-6));
      expect(km(army(met, 'e')), closeTo(15 - days * 25, 1e-6));
    });

    test('the same meeting time in one long advance', () {
      final hourly = hours(game(headOn), 24);
      final once = advance(game(headOn), map, const Duration(hours: 24));
      expect(once.battles.single.startedAt, hourly.battles.single.startedAt);
      expect(km(army(once, 'w')), closeTo(km(army(hourly, 'w')), 1e-9));
    });

    test('losses start at the meeting, not at the end of the advance', () {
      final state = hours(game(headOn), 24);
      final battle = state.battles.single;
      expect(battle.lossesTotal['p1'], greaterThan(0));
      expect(
        state.events.whereType<BattleStarted>().single.time,
        battle.startedAt,
      );
    });

    test('armies of the same player pass each other', () {
      // 6 hours: past each other (15 km apart), not yet at the far city.
      final state = hours(
        game([onR7('w', 'p1', 'C'), onR7('w2', 'p1', 'E')]),
        6,
      );
      expect(state.battles, isEmpty);
    });

    test(
      'a standing army is met near its end; only the marcher was halted',
      () {
        final state = hours(
          game([
            onR7('w', 'p1', 'C'),
            onR7('e', 'p2', 'E', progress: 0.1, moving: false),
          ]),
          18, // met after some 13 hours, on neutral then enemy road
        );
        final battle = state.battles.single;
        expect(battle.provinceId, 'E'); // nearer Eastholm: its owner defends
        expect(battle.haltedIds, ['w']);
      },
    );
  });

  group('a broken army', () {
    /// [state] advanced until a battle is over (at most 10 days).
    GameState fought(GameState state) {
      var next = state;
      for (var h = 0; h < 240 && next.finishedBattles.isEmpty; h++) {
        next = advance(next, map, const Duration(hours: 1));
      }
      expect(next.finishedBattles, hasLength(1));
      return next;
    }

    /// Eastholm's, broken, fleeing to Midvale from [at] km (from Midvale).
    Army fleeing(double at, {int men = 2000}) =>
        onR7('e', 'p2', 'E', progress: 1 - at / 15, men: men, morale: 20);

    test('can\'t pass an enemy in its way: it fights to the end', () {
      final start = game([
        onR7('w', 'p1', 'C', progress: 0.2, moving: false),
        fleeing(8),
      ]);
      final met = hours(start, 4).battles.single;
      expect(met.corneredIds, ['e']);
      final state = fought(start);
      expect(state.armies.map((a) => a.id), ['w']);
      expect(state.events.whereType<ArmyDestroyed>(), hasLength(1));
      expect(state.events.whereType<ArmyBroke>(), isEmpty);
    });

    test('that wins through marches on, still broken', () {
      final state = fought(
        game([
          onR7('w', 'p1', 'C', progress: 0.2, men: 500, moving: false),
          fleeing(8, men: 10000),
        ]),
      );
      final e = army(state, 'e');
      expect(state.finishedBattles.single.winnerId, 'p2');
      expect(e.moving, isTrue);
      expect(destinationOf(e, map), 'C');
      expect(e.morale, 20);
    });

    test('is caught by a faster enemy behind it, not by one in reach', () {
      // On Westmark's road: 20 km a day for Eastholm, 25 for Westmark.
      final start = game([
        onR7('w', 'p1', 'E', progress: 4 / 15), // at 11 km
        fleeing(10),
      ]).copyWith(roads: roadsHeldBy('p1', map));
      expect(hours(start, 3).battles, isEmpty); // 1 km apart, then less
      final battle = hours(start, 5).battles.single;
      expect(battle.corneredIds, ['e']);
    });

    test('isn\'t fought again by the winner right behind it', () {
      var state = fought(
        game([
          onR7('w', 'p1', 'C'),
          onR7('e', 'p2', 'E', men: 5000, morale: 30),
        ]),
      );
      expect(army(state, 'e').morale, lessThan(breakMorale));
      while (army(state, 'e').roadId != null) {
        expect(state.battles, isEmpty);
        state = hours(state, 1);
      }
      expect(army(state, 'e').provinceId, 'E'); // home
    });

    test('one that breaks with the enemy on its way back is cornered', () {
      final start = game([
        onR7('w', 'p1', 'C', progress: 5 / 15, men: 3000, morale: 30),
        onR7('e', 'p2', 'C', progress: 3 / 15), // right behind it
      ]);
      final met = advance(start, map, Duration.zero);
      expect(met.battles.single.corneredIds, isEmpty); // not broken yet
      final state = fought(start);
      expect(state.finishedBattles.single.battle.corneredIds, ['w']);
      expect(state.armies.map((a) => a.id), ['e']);
      expect(state.events.whereType<ArmyBroke>(), isEmpty);
    });

    test('and a broken enemy avoid each other', () {
      final state = hours(
        game([
          onR7('w', 'p1', 'C', progress: 0.4, morale: 20),
          onR7('e', 'p2', 'E', progress: 0.4, morale: 20),
        ]),
        6,
      );
      expect(state.battles, isEmpty);
      expect(km(army(state, 'w')), greaterThan(km(army(state, 'e'))));
    });

    test('joins a battle in its way, but not the one it fled', () {
      var state = hours(game([onR7('w', 'p1', 'C'), onR7('e', 'p2', 'E')]), 8);
      final spot = state.battles.single.atKm;
      // Westmark's, on its way back to Midvale from beyond the battle.
      final beyond = onR7(
        'w2',
        'p1',
        'E',
        progress: 1 - (spot + 4) / 15,
        men: 3000,
        morale: 20,
      );
      state = state.copyWith(armies: [...state.armies, beyond]);
      final joined = hours(state, 5).battles.single;
      expect(joined.armyIds, contains('w2'));
      expect(joined.corneredIds, ['w2']);

      // Two against one: the weak one breaks and goes, the other fights on.
      state = game([
        onR7('w', 'p1', 'C', progress: 0.3, men: 3000, morale: 27),
        onR7('w2', 'p1', 'C', progress: 0.29),
        onR7('e', 'p2', 'E', progress: 0.5),
      ]);
      while (state.events.whereType<ArmyBroke>().isEmpty) {
        state = hours(state, 1);
      }
      state = hours(state, 2);
      expect(state.battles, hasLength(1));
      expect(battleOf(state, army(state, 'w')), isNull);
      expect(army(state, 'w').moving, isTrue);
    });

    test('cornered: saved and read back; older saves have none', () {
      final state = hours(
        game([onR7('w', 'p1', 'C', progress: 0.2, moving: false), fleeing(8)]),
        4,
      );
      final json = jsonDecode(
        jsonEncode(gameStateToJson(state)),
      ) as Map<String, dynamic>;
      expect(gameStateFromJson(json).battles.single.corneredIds, ['e']);
      ((json['battles'] as List).single as Map).remove('corneredIds');
      expect(gameStateFromJson(json).battles.single.corneredIds, isEmpty);
    });
  });

  group('joining', () {
    /// Westmark and Eastholm fighting halfway along r7, with [joiner] then
    /// set off from its start, and [hours] story hours later.
    GameState joinedBy(Army joiner, int hours0) {
      // They meet after under 7 hours; a battle lasts about a day.
      var state = hours(game([onR7('w', 'p1', 'C'), onR7('e', 'p2', 'E')]), 8);
      state = state.copyWith(armies: [...state.armies, joiner]);
      return hours(state, hours0);
    }

    test('a friend marching up stops within its reach of the spot', () {
      // 7.5 km to the spot: within reach after under 6 hours.
      final state = joinedBy(onR7('w2', 'p1', 'C'), 8);
      final battle = state.battles.single;
      expect(battle.armyIds, ['w', 'e', 'w2']);
      expect(battle.haltedIds, contains('w2')); // marches on afterwards
      final w2 = army(state, 'w2');
      expect(w2.moving, isFalse);
      expect(battle.atKm - km(w2), closeTo(roadReachKm(10000), 1e-6));
      expect(battle.plan.keys, contains('w2')); // fighting, planned in
    });

    test('a third player joins as a third side', () {
      final state = joinedBy(onR7('t', 'p3', 'C', men: 5000), 8);
      final battle = state.battles.single;
      expect(battle.armyIds, contains('t'));
      expect(
        battleSides(state, battle).map((s) => s.playerId),
        containsAll(['p1', 'p2', 'p3']),
      );
    });

    test('an army moving away from the spot does not join', () {
      // Starts 2 km from the spot, marching back to Midvale.
      final state = joinedBy(
        onR7('w2', 'p1', 'E', progress: 1 - 23 / r7.length),
        2,
      );
      expect(state.battles.single.armyIds, isNot(contains('w2')));
      expect(army(state, 'w2').moving, isTrue);
    });

    test('road battle events name the road', () {
      final state = hours(
        game([onR7('w', 'p1', 'C'), onR7('e', 'p2', 'E')]),
        24,
      );
      expect(state.events.whereType<BattleStarted>().single.roadId, 'r7');
    });
  });

  group('end of a road battle', () {
    /// [state] advanced hour by hour until its battle is over (at most 10
    /// days), even one that began within the same hour.
    GameState untilPeace(GameState state) {
      var next = state;
      for (var h = 0; h < 240; h++) {
        next = advance(next, map, const Duration(hours: 1));
        if (next.finishedBattles.isNotEmpty) return next;
      }
      fail('the battle never ended');
    }

    test('the loser turns back the way it came, the winner marches on', () {
      final state = untilPeace(
        game([
          onR7('w', 'p1', 'C'),
          onR7('e', 'p2', 'E', men: 5000, morale: 30),
        ]),
      );
      final e = army(state, 'e');
      expect(e.moving, isTrue);
      expect(destinationOf(e, map), 'E'); // back home
      final broke = state.events.whereType<ArmyBroke>().single;
      expect(broke.retreatToId, 'E');
      final w = army(state, 'w');
      expect(w.moving, isTrue);
      expect(destinationOf(w, map), 'E'); // on its way
      expect(state.events.whereType<BattleEnded>().single.winnerId, 'p1');
    });

    test('pulling out costs morale, and going away starts no new battle', () {
      var state = hours(game([onR7('w', 'p1', 'C'), onR7('e', 'p2', 'E')]), 24);
      final before = army(state, 'w').morale;
      state = orderMove(state, map, 'p1', 'w', 'C'); // back to Midvale
      expect(army(state, 'w').morale, before - pullOutMorale);
      state = hours(state, 2);
      expect(state.battles, isEmpty);
      expect(army(state, 'w').moving, isTrue);
    });
  });
}
