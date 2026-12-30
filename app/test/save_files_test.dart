import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/load_dialog.dart';
import 'package:openprovinces/game/local_games.dart';
import 'package:openprovinces/game/save_files.dart';

void main() {
  late GameMap map;
  late Directory temp;

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  setUp(() => temp = Directory.systemTemp.createTempSync('saves_test'));
  tearDown(() => temp.deleteSync(recursive: true));

  /// The test game, [hours] story hours in.
  SavedGame game(int hours, {String id = 'g1'}) => (
    gameId: id,
    state: advance(
      newGame(
        map: map,
        players: const [
          Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
          Player(id: 'p2', name: 'Eastholm', capitalId: 'E', isBot: true),
        ],
        start: DateTime.utc(1914, 6, 1),
        startingGuns: 50,
      ),
      map,
      Duration(hours: hours),
    ),
    playerId: 'p1',
    mapAsset: 'test_map',
  );

  test('saveName: the story time, then when it was saved', () {
    expect(
      saveName(DateTime.utc(1914, 6, 3, 8), DateTime(2026, 12, 29, 10, 42)),
      '1914-06-03 08h - saved 2026-12-29 10-42.json',
    );
  });

  test('a save file reads back the game, who plays and the map', () {
    final saved = game(30);
    final read = fromFileJson(
      jsonDecode(jsonEncode(toFileJson(saved, DateTime(2026, 12, 29))))
          as Map<String, dynamic>,
      unnamed: 'x',
    );
    expect(read.gameId, 'g1');
    expect(read.playerId, 'p1');
    expect(read.mapAsset, 'test_map');
    expect(
      jsonEncode(gameStateToJson(read.state)),
      jsonEncode(gameStateToJson(saved.state)),
    );
  });

  test('one autosave per game, the last played first', () async {
    final store = SaveStore(temp);
    // Without waiting for each other: written one after the other.
    await Future.wait([
      store.keep(game(10, id: 'a'), now: DateTime(2026, 12, 30, 10)),
      store.keep(game(20, id: 'b'), now: DateTime(2026, 12, 30, 11)),
      store.keep(game(30, id: 'a'), now: DateTime(2026, 12, 30, 12)),
    ]);
    await store.save(game(5, id: 'a')); // a save isn't a game to go on with
    final games = await store.games();
    expect([for (final g in games) g.game.gameId], ['a', 'b']);
    expect(games.first.game.state.gameTime, DateTime.utc(1914, 6, 2, 6));
    expect(games.first.savedAt, DateTime(2026, 12, 30, 12));
    // Nothing left beside.
    expect(temp.listSync().where((f) => f.path.endsWith('.tmp')), isEmpty);
  });

  test("deleting a game: its autosaves only, a sync's copy too", () async {
    final store = SaveStore(temp);
    await store.keep(game(10, id: 'a'));
    await store.keep(game(20, id: 'b'));
    await store.save(game(10, id: 'a'));
    File('${temp.path}/${autosaveName('a')}')
        .copySync('${temp.path}/autosave a-PC.json');
    expect(await store.games(), hasLength(2)); // the copy isn't a third

    await store.delete('a');
    expect((await store.games()).single.game.gameId, 'b');
    expect((await store.list()).where((s) => !s.autosave), hasLength(1));
    expect(temp.listSync(), hasLength(2));
  });

  test('files from before games had ids', () async {
    final store = SaveStore(temp);
    void old(String name, int hours) => File('${temp.path}/$name.json')
        .writeAsStringSync(
          jsonEncode(
            toFileJson(game(hours), DateTime(2026, 12, 29))..remove('gameId'),
          ),
        );
    old('autosave', 40);
    old('1914-06-03 08h - saved 2026-12-29 10-42', 56);

    // The old autosave is a game, which goes on in the same file.
    final before = (await store.games()).single.game;
    expect(before.state.gameTime, DateTime.utc(1914, 6, 2, 16));
    await store.keep(before);
    expect(temp.listSync(), hasLength(2));

    // An old save is always the same game.
    final save = (await store.list()).singleWhere((s) => !s.autosave).file;
    expect((await store.load(save)).gameId, (await store.load(save)).gameId);
  });

  test("a game's id never makes a path", () {
    expect(autosaveName('../../x:y'), 'autosave ______x_y.json');
  });

  test('the store: saves, the autosave, newest first, load', () async {
    final store = SaveStore(Directory('${temp.path}/saves'));
    expect(await store.list(), isEmpty); // no folder yet
    await store.save(game(10), now: DateTime(2026, 12, 29, 10));
    await store.save(game(20), now: DateTime(2026, 12, 29, 11));
    await store.keep(game(30), now: DateTime(2026, 12, 29, 12));
    // The autosave is overwritten, not added.
    await store.keep(game(40), now: DateTime(2026, 12, 29, 13));
    // Not a save: left out.
    File('${store.folder.path}/notes.json').writeAsStringSync('{}');

    final saves = await store.list();
    expect([for (final s in saves) s.autosave], [true, false, false]);
    expect(saves.first.storyTime, DateTime.utc(1914, 6, 2, 16)); // 40 h in
    expect(saves[1].savedAt, DateTime(2026, 12, 29, 11));

    final loaded = await store.load(saves[1].file);
    expect(loaded.state.gameTime, DateTime.utc(1914, 6, 1, 20));
    expect(loaded.playerId, 'p1');
  });

  testWidgets('the Load list: story time, saved when, autosave marked', (
    tester,
  ) async {
    final entries = <SaveEntry>[
      (
        file: File('a.json'),
        autosave: true,
        storyTime: DateTime.utc(1914, 6, 2, 16),
        savedAt: DateTime(2026, 12, 29, 13, 5),
      ),
      (
        file: File('b.json'),
        autosave: false,
        storyTime: DateTime.utc(1914, 6, 1, 20),
        savedAt: DateTime(2026, 12, 29, 11),
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LoadDialog(saves: Future.value(entries))),
      ),
    );
    await tester.pump();
    expect(find.text('2 June 1914, 16:00'), findsOneWidget);
    expect(find.text('Autosave 29/12/2026 13:05'), findsOneWidget);
    expect(find.text('Saved 29/12/2026 11:00'), findsOneWidget);
  });
}
