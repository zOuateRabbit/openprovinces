import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:server/server.dart';
import 'package:test/test.dart';

void main() {
  final maps = Directory('../app/assets/maps');
  final map = GameMap.fromJson(
    jsonDecode(File('${maps.path}/test_map.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  final noon = DateTime.utc(2026, 12, 29, 12);

  /// Westmark (p1, human) against Eastholm (p2, a bot), at [speed].
  GameState game({double speed = 24}) => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E', isBot: true),
    ],
    start: DateTime.utc(1914, 6, 1),
    settings: MatchSettings(speed: speed),
  );

  ServerMatch match({double speed = 24, DateTime? updatedAt}) =>
      (map: 'test_map', updatedAt: updatedAt, state: game(speed: speed));

  group('tickMatch', () {
    test('a copied save is only stamped: it starts from now', () {
      final ticked = tickMatch(match(), map, noon);
      expect(ticked.updatedAt, noon);
      expect(ticked.state.gameTime, game().gameTime);
    });

    test('real time × speed: at 24×, 24 story minutes a real minute', () {
      final minute = noon.add(const Duration(minutes: 1));
      final ticked = tickMatch(match(updatedAt: noon), map, minute);
      expect(ticked.updatedAt, minute);
      expect(
        ticked.state.gameTime,
        game().gameTime.add(const Duration(minutes: 24)),
      );
    });

    test('at 1440×, a real minute is a story day, the bots playing', () {
      final minute = noon.add(const Duration(minutes: 1));
      final ticked = tickMatch(
        match(speed: 1440, updatedAt: noon),
        map,
        minute,
      );
      final byEngine = advanceWithBots(
        game(speed: 1440),
        map,
        const Duration(days: 1),
      );
      expect(gameStateToJson(ticked.state), gameStateToJson(byEngine));
      // Eastholm's bot gave orders on the way.
      expect(ticked.state.armies.where((a) => a.ownerId == 'p2'), isNotEmpty);
    });

    test('a clock gone back: nothing moves', () {
      final m = match(updatedAt: noon);
      expect(
        tickMatch(m, map, noon.subtract(const Duration(minutes: 5))),
        same(m),
      );
    });
  });

  group('tickWithOrders', () {
    final minute = noon.add(const Duration(minutes: 1));
    const march = MarchOrder('army-1', 'E'); // Westmark's army

    PendingOrder pending(
      int id,
      Map<String, dynamic> body, {
      String playerId = 'p1',
      Duration after = const Duration(seconds: 30),
    }) => (id: id, playerId: playerId, body: body, receivedAt: noon.add(after));

    test('an order is given at its story moment, time going on after', () {
      // At 1440×, half a real minute is half a story day.
      final ticked = tickWithOrders(
        match(speed: 1440, updatedAt: noon),
        map,
        minute,
        [pending(7, march.toJson())],
      );
      final half = const Duration(hours: 12);
      var expected = advanceWithBots(game(speed: 1440), map, half);
      expected = march.apply(expected, map, 'p1');
      expected = advanceWithBots(expected, map, half);
      expect(gameStateToJson(ticked.match.state), gameStateToJson(expected));
      expect(ticked.match.updatedAt, minute);
      expect(ticked.outcomes, [
        (id: 7, storyTime: game().gameTime.add(half), reason: null),
      ]);
    });

    test('oldest first; refused or bad ones rejected, the others go on', () {
      final ticked = tickWithOrders(
        match(speed: 1440, updatedAt: noon),
        map,
        minute,
        [
          pending(4, march.toJson(), after: const Duration(seconds: 50)),
          pending(3, {'kind': 'fly'}, after: const Duration(seconds: 40)),
          // Eastholm can't move Westmark's army.
          pending(2, march.toJson(), playerId: 'p2'),
          // Arrived before the last tick: given at its start.
          pending(
            1,
            const PauseRecruitmentOrder('A', true).toJson(),
            after: const Duration(seconds: -5),
          ),
        ],
      );
      final start = game().gameTime;
      expect(ticked.outcomes.map((o) => o.id), [1, 2, 3, 4]);
      expect(ticked.outcomes[0].storyTime, start);
      expect(ticked.outcomes[1].reason, isNotNull);
      expect(ticked.outcomes[2].reason, contains('fly'));
      expect(ticked.outcomes[3].reason, isNull);
      expect(
        ticked.outcomes[3].storyTime,
        start.add(const Duration(hours: 20)),
      );
      expect(ticked.match.state.gameTime, start.add(const Duration(days: 1)));
    });

    test('a match won on the way: it stops there, later orders refused', () {
      final start = game(speed: 1440);
      // Eastholm has nothing left: Westmark wins at the first step.
      final won = start.copyWith(
        armies: [
          for (final a in start.armies)
            if (a.ownerId == 'p1') a,
        ],
        provinces: {
          for (final MapEntry(:key, :value) in start.provinces.entries)
            key: value.ownerId == 'p2'
                ? ProvinceState(ownerId: null, morale: 50)
                : value,
        },
      );
      final ticked = tickWithOrders(
        (map: 'test_map', updatedAt: noon, state: won),
        map,
        minute,
        [pending(1, march.toJson(), after: const Duration(seconds: 50))],
      );
      expect(ticked.match.state.victory!.winnerId, 'p1');
      expect(
        ticked.match.state.gameTime.isBefore(
          start.gameTime.add(const Duration(hours: 20)),
        ),
        isTrue,
      );
      expect(ticked.outcomes.single.reason, 'The match is over');
    });

    test('a match not ticked yet: stamped, its orders given at once', () {
      final ticked = tickWithOrders(match(), map, noon, [
        pending(1, march.toJson()),
      ]);
      expect(ticked.match.updatedAt, noon);
      expect(
        gameStateToJson(ticked.match.state),
        gameStateToJson(march.apply(game(), map, 'p1')),
      );
      expect(ticked.outcomes.single.storyTime, game().gameTime);
    });

    test('a clock gone back: nothing moves, the orders wait', () {
      final m = match(updatedAt: noon);
      final ticked = tickWithOrders(
        m,
        map,
        noon.subtract(const Duration(minutes: 5)),
        [pending(1, march.toJson())],
      );
      expect(ticked.match, same(m));
      expect(ticked.outcomes, isEmpty);
    });
  });

  group('match files', () {
    test('read back the same', () {
      final m = match(updatedAt: noon);
      final back = matchFromJson(
        jsonDecode(jsonEncode(matchToJson(m))) as Map<String, dynamic>,
      );
      expect(back.map, 'test_map');
      expect(back.updatedAt, noon);
      expect(gameStateToJson(back.state), gameStateToJson(m.state));
    });

    test("an app save is read: its map is its asset, no updatedAt", () {
      final save = {
        'storyTime': '1914-06-01T00:00:00.000Z',
        'savedAt': '2026-12-28T10:42:00.000Z',
        'playerId': 'p1',
        'mapAsset': 'test_map',
        'game': gameStateToJson(game()),
      };
      final m = matchFromJson(save);
      expect(m.map, 'test_map');
      expect(m.updatedAt, isNull);
    });

    test('not a match: refused', () {
      expect(
        () => matchFromJson({'hello': 1}),
        throwsA(isA<FormatException>()),
      );
    });
  });

  test('tickFolder: every match ticked and written back; a bad one '
      'leaves the others', () {
    final folder = Directory.systemTemp.createTempSync('matches');
    addTearDown(() => folder.deleteSync(recursive: true));
    File('${folder.path}/a.json')
        .writeAsStringSync(jsonEncode(matchToJson(match(updatedAt: noon))));
    File('${folder.path}/broken.json').writeAsStringSync('{not json');
    File('${folder.path}/notes.txt').writeAsStringSync('not a match');

    final later = noon.add(const Duration(minutes: 10));
    final results = tickFolder(folder, maps, later);
    expect(results.map((r) => r.name), ['a.json', 'broken.json']);
    expect(results.first.error, isNull);
    expect(results.first.to, game().gameTime.add(const Duration(hours: 4)));
    expect(results.last.error, isA<FormatException>());

    final written = matchFromJson(
      jsonDecode(File('${folder.path}/a.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    expect(written.updatedAt, later);
    expect(written.state.gameTime, results.first.to);
    // Written whole: no temporary file left.
    expect(folder.listSync().map((f) => f.uri.pathSegments.last).toSet(), {
      'a.json',
      'broken.json',
      'notes.txt',
    });
  });
}
