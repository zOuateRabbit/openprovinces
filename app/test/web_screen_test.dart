import 'dart:io';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/local_games.dart';
import 'package:openprovinces/game/open_game.dart';
import 'package:openprovinces/game/save_files.dart';
import 'package:openprovinces/map/map_screen.dart';
import 'package:openprovinces/map/map_view.dart';

/// The game screen as in a browser (no files), and its keys while typing.
void main() {
  Future<void> open(WidgetTester tester, {required bool files}) async {
    // This folder is never made: these tests save nothing.
    final games = files ? SaveStore(Directory('no saves')) : MemoryGames();
    // Real file reading (the map) never finishes on the tests' fake clock.
    final game = await tester.runAsync(() => newTestGame(games));
    await tester.pumpWidget(
      MaterialApp(
        home: MapScreen(open: game!, games: games),
      ),
    );
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Settings'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1)); // the page comes in
  }

  testWidgets('with files: Save and Load, in the settings', (tester) async {
    await open(tester, files: true);
    final game = tester.widget<MapView>(find.byType(MapView)).game
      ..togglePause(); // running
    await tester.pump(const Duration(milliseconds: 100));
    await openSettings(tester);
    expect(find.text('Save'), findsOneWidget);
    expect(game.paused, isTrue);
    // Real file reading (the saves folder) never finishes on the fake clock.
    await tester.runAsync(() async {
      await tester.tap(find.text('Load a save'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    await tester.pump(const Duration(seconds: 1)); // back, the dialog opens
    expect(find.byType(Dialog), findsOneWidget);
    expect(game.paused, isTrue); // it waits for the choice
    Navigator.of(tester.element(find.byType(Dialog))).pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(MapView), findsOneWidget);
    expect(game.paused, isFalse); // nothing loaded: it goes on
  });

  testWidgets('without files (a browser): no Save, Load or autosave, and '
      'Ctrl+S and Ctrl+O are left to the browser', (tester) async {
    await open(tester, files: false);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    expect(game.onStoryMidnight, isNull);
    await openSettings(tester);
    expect(find.text('Save'), findsNothing);
    expect(find.text('Load a save'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.keyS), isFalse);
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.keyO), isFalse);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  });

  testWidgets('typing in a text field gives no order', (tester) async {
    await open(tester, files: true);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    showDialog<void>(
      context: tester.element(find.byType(MapView)),
      builder: (_) => const AlertDialog(content: TextField(autofocus: true)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Handled by the game, a key would never reach the field.
    for (final key in [
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.keyP,
    ]) {
      await tester.sendKeyEvent(key);
    }
    expect(game.paused, isTrue);
    expect(game.speed, 24);
  });

  testWidgets('About: the licence and the source code', (tester) async {
    await open(tester, files: false);
    await openSettings(tester);
    final licence = find.text('Licence and source code');
    await tester.ensureVisible(licence);
    await tester.pump();
    await tester.tap(licence);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('GNU Affero'), findsOneWidget);
    expect(find.text('Source code'), findsOneWidget);
  });
}
