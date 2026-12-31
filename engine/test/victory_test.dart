import 'dart:convert';

import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();
  const hour = Duration(hours: 1);
  const day = Duration(days: 1);
  final start = DateTime.utc(1914, 6, 1);

  /// Westmark (p1) and Eastholm (p2, a bot if [bot]), their cities as in
  /// [owners] (the others neutral), calm, and [armies] on the map.
  GameState game(
    Map<String, String> owners, {
    List<Army> armies = const [],
    VictoryRules rules = const VictoryRules(),
    bool bot = false,
  }) {
    final state = newGame(
      map: map,
      players: [
        const Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E', isBot: bot),
      ],
      start: start,
      settings: MatchSettings(victory: rules),
    );
    return state.copyWith(
      armies: armies,
      provinces: {
        for (final p in map.provinces)
          p.id: ProvinceState(
            ownerId: owners[p.id],
            homeOwnerId: owners[p.id],
            morale: 100,
          ),
      },
    );
  }

  Army army(String owner, String city) => Army(
    id: 'a-$owner',
    name: '1st Army',
    ownerId: owner,
    units: const {'infantry': 1000},
    provinceId: city,
  );

  GameState owned(GameState s, String city, String? owner) => s.copyWith(
    provinces: {
      ...s.provinces,
      city: ProvinceState(ownerId: owner, homeOwnerId: owner, morale: 100),
    },
  );

  Player player(GameState s, String id) =>
      s.players.firstWhere((p) => p.id == id);

  Iterable<T> events<T>(GameState s) => s.events.whereType<T>();

  const both = {'A': 'p1', 'E': 'p2'};
  const allCapitals = {'A': 'p1', 'E': 'p1', 'D': 'p2'};

  group('defeated', () {
    test('no city and no army: out, and the last one standing wins', () {
      final state = advance(game(const {'A': 'p1'}), map, hour);
      expect(player(state, 'p2').eliminated, isTrue);
      expect(events<NationDefeated>(state).single.playerId, 'p2');
      final victory = state.victory!;
      expect(victory.winnerId, 'p1');
      expect(victory.condition, VictoryCondition.enemiesDefeated);
      expect(victory.time, state.gameTime);
      expect(events<MatchWon>(state).single.winnerId, 'p1');
    });

    test('with an army left, or a city, it is still in', () {
      for (final state in [
        game(const {'A': 'p1'}, armies: [army('p2', 'D')]),
        game(both),
      ]) {
        final later = checkVictory(state, map);
        expect(player(later, 'p2').eliminated, isFalse);
        expect(later.victory, isNull);
      }
    });

    test('nobody left: nobody wins', () {
      final state = advance(game(const {}), map, hour);
      expect(state.victory, isNotNull);
      expect(state.victory!.winnerId, isNull);
    });

    test('the match goes on between those left', () {
      final two = game(both);
      final state = checkVictory(
        two.copyWith(
          players: [
            ...two.players,
            const Player(id: 'p3', name: 'Southfen', capitalId: 'D'),
          ],
        ),
        map,
      );
      expect(player(state, 'p3').eliminated, isTrue);
      expect(state.victory, isNull);
    });

    test('a match of one nation is never won', () {
      final state = advance(allWestmark(map), map, day * 2);
      expect(state.victory, isNull);
      expect(state.gameTime, start.add(day * 2));
    });

    test('a rebel city goes to nobody rather than to a defeated nation', () {
      final base = game(both);
      final unhappy = base.copyWith(
        players: [player(base, 'p1'), player(base, 'p2').defeated()],
        provinces: {
          ...base.provinces,
          'C': ProvinceState(ownerId: 'p1', previousOwnerId: 'p2', morale: 0),
        },
      );
      // Midnight after midnight, until it rebels.
      for (var i = 1; i < 200; i++) {
        final state = rebel(unhappy, map, start.add(day * i));
        final rebelled = events<ProvinceRebelled>(state).firstOrNull;
        if (rebelled == null) continue;
        expect(rebelled.toOwnerId, isNull);
        expect(state.provinces['C']!.ownerId, isNull);
        return;
      }
      fail('It never rebelled');
    });
  });

  group('holding all capitals', () {
    test('wins after a day, to the moment, and stops the clock', () {
      final state = advance(game(allCapitals), map, hour);
      final near = events<VictoryNear>(state).single;
      expect(
        (near.playerId, near.condition),
        ('p1', VictoryCondition.allCapitals),
      );
      expect(near.wonAt, near.time.add(day));
      expect(state.victory, isNull);

      final before = advance(state, map, day - const Duration(minutes: 1));
      expect(before.victory, isNull);
      expect(events<VictoryNear>(before), hasLength(1)); // said once

      final won = advance(before, map, day * 3);
      expect(won.victory!.winnerId, 'p1');
      expect(won.victory!.condition, VictoryCondition.allCapitals);
      expect(won.gameTime, near.wonAt);
      expect(won.claims, isEmpty);
    });

    test('lost in time: prevented, and a day again from scratch', () {
      final near = advance(game(allCapitals), map, hour * 20);
      final lost = advance(owned(near, 'E', 'p2'), map, hour);
      expect(lost.claims, isEmpty);
      expect(events<VictoryPrevented>(lost).single.playerId, 'p1');
      final again = advance(owned(lost, 'E', 'p1'), map, hour * 20);
      expect(again.victory, isNull);
      expect(events<VictoryNear>(again), hasLength(2));
    });

    test('not in the settings: it wins nothing', () {
      final state = game(
        allCapitals,
        rules: const VictoryRules(allCapitals: false),
      );
      final later = advance(state, map, day * 2);
      expect(later.claims, isEmpty);
      expect(later.victory, isNull);
    });
  });

  group('holding a share of the provinces', () {
    const rules = VictoryRules(allCapitals: false, provincePercent: 80);

    test('4 cities of 5 are 80 %, 3 are not', () {
      const four = {'A': 'p1', 'B': 'p1', 'C': 'p1', 'D': 'p1', 'E': 'p2'};
      final state = game(four, rules: rules);
      expect(meets(state, 'p1', VictoryCondition.provinceShare), isTrue);
      final three = owned(state, 'D', null);
      expect(meets(three, 'p1', VictoryCondition.provinceShare), isFalse);
      final won = advance(state, map, hour * 26);
      expect(won.victory!.condition, VictoryCondition.provinceShare);
    });
  });

  group('once it is over', () {
    final over = advance(game(const {'A': 'p1'}), map, hour);

    test('nothing moves, bots or not', () {
      expect(advance(over, map, day), same(over));
      expect(runBots(over, map), same(over));
      expect(advanceWithBots(over, map, day), same(over));
    });

    test('a long advance with bots ends at the victory', () {
      final state = game(
        allCapitals,
        bot: true,
      ).copyWith(armies: [army('p1', 'C')]);
      // D is the bot's only city, without troops: it can't take one back.
      final won = advanceWithBots(state, map, day * 10);
      expect(won.victory!.winnerId, 'p1');
      expect(won.gameTime.isBefore(start.add(day * 10)), isTrue);
    });

    test('orders are refused', () {
      const order = MarchOrder('a-p1', 'C');
      final running = game(both, armies: [army('p1', 'A')]);
      expect(order.give(running, map, 'p1').armies.single.moving, isTrue);
      final ended = running.copyWith(victory: over.victory);
      expect(() => order.give(ended, map, 'p1'), throwsStateError);
    });
  });

  test('are saved, and missing in older saves', () {
    final near = advance(game(allCapitals), map, hour);
    final won = advance(near, map, day * 2);
    Map<String, dynamic> json(GameState s) =>
        jsonDecode(jsonEncode(gameStateToJson(s))) as Map<String, dynamic>;
    expect(
      wonAt(gameStateFromJson(json(near)).claims.single),
      wonAt(near.claims.single),
    );
    final loaded = gameStateFromJson(json(won)).victory!;
    expect(
      (loaded.winnerId, loaded.condition, loaded.time),
      ('p1', VictoryCondition.allCapitals, won.gameTime),
    );
    final old = gameStateFromJson(
      json(near)
        ..remove('claims')
        ..remove('victory'),
    );
    expect(old.claims, isEmpty);
    expect(old.victory, isNull);
  });
}
