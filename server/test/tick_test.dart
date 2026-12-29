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
  GameState game({double speed = 1}) => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E', isBot: true),
    ],
    start: DateTime.utc(1914, 6, 1),
    settings: MatchSettings(speed: speed),
  );

  ServerMatch match({double speed = 1, DateTime? updatedAt}) =>
      (map: 'test_map', updatedAt: updatedAt, state: game(speed: speed));

  group('tickMatch', () {
    test('a copied save is only stamped: it starts from now', () {
      final ticked = tickMatch(match(), map, noon);
      expect(ticked.updatedAt, noon);
      expect(ticked.state.gameTime, game().gameTime);
    });

    test('real time × speed: 1× is 24 story minutes a real minute', () {
      final minute = noon.add(const Duration(minutes: 1));
      final ticked = tickMatch(match(updatedAt: noon), map, minute);
      expect(ticked.updatedAt, minute);
      expect(
        ticked.state.gameTime,
        game().gameTime.add(const Duration(minutes: 24)),
      );
    });

    test('at 60×, a real minute is a story day, the bots playing', () {
      final minute = noon.add(const Duration(minutes: 1));
      final ticked = tickMatch(match(speed: 60, updatedAt: noon), map, minute);
      final byEngine = advanceWithBots(
        game(speed: 60),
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
    expect(results.map((r) => r.file), ['a.json', 'broken.json']);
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
