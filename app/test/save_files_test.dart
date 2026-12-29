import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/load_dialog.dart';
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
  SavedGame game(int hours) => (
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
    );
    expect(read.playerId, 'p1');
    expect(read.mapAsset, 'test_map');
    expect(
      jsonEncode(gameStateToJson(read.state)),
      jsonEncode(gameStateToJson(saved.state)),
    );
  });

  test('the store: saves, the autosave slot, newest first, load', () async {
    final store = SaveStore(Directory('${temp.path}/saves'));
    expect(await store.list(), isEmpty); // no folder yet
    await store.save(game(10), now: DateTime(2026, 12, 29, 10));
    await store.save(game(20), now: DateTime(2026, 12, 29, 11));
    await store.save(game(30), now: DateTime(2026, 12, 29, 12), autosave: true);
    // The autosave slot is overwritten, not added.
    await store.save(game(40), now: DateTime(2026, 12, 29, 13), autosave: true);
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
