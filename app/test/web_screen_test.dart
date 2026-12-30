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

  testWidgets('with files: Save and Load', (tester) async {
    await open(tester, files: true);
    expect(find.byTooltip('Save (Ctrl+S)'), findsOneWidget);
    expect(find.byTooltip('Load (Ctrl+O)'), findsOneWidget);
  });

  testWidgets('without files (a browser): no Save, Load or autosave, and '
      'Ctrl+S and Ctrl+O are left to the browser', (tester) async {
    await open(tester, files: false);
    expect(find.byTooltip('Save (Ctrl+S)'), findsNothing);
    expect(find.byTooltip('Load (Ctrl+O)'), findsNothing);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    expect(game.onStoryMidnight, isNull);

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
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.keyP,
    ]) {
      await tester.sendKeyEvent(key);
    }
    expect(game.paused, isTrue);
    expect(game.speed, 1);
  });

  testWidgets('About: the licence and the source code', (tester) async {
    await open(tester, files: false);
    await tester.tap(find.byTooltip('About, source code'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('GNU Affero'), findsOneWidget);
    expect(find.text('Source code'), findsOneWidget);
  });
}
