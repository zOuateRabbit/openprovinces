import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/event_toasts.dart';
import 'package:openprovinces/game/local_games.dart';
import 'package:openprovinces/game/open_game.dart';
import 'package:openprovinces/map/map_screen.dart';
import 'package:openprovinces/map/map_view.dart';
import 'package:openprovinces/map/unit_symbols.dart';
import 'package:openprovinces/settings.dart';
import 'package:openprovinces/settings_screen.dart';

import 'fake_forum.dart';

void main() {
  setUp(resetSettings); // they are globals
  tearDownAll(resetSettings);

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pump();
    await tester.tap(what);
    await settle(tester);
  }

  testWidgets('each setting changes, and Reset puts them back', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tap(tester, find.text('Dark'));
    await tap(tester, find.text('Moving map on the welcome page'));
    await tap(tester, find.text('App icons'));
    await tap(tester, find.text('News on the map'));
    await tap(tester, find.text('Side panel'));
    await tap(tester, find.text('240×'));
    expect(themeMode.value, ThemeMode.dark);
    expect(movingWelcome.value, isFalse);
    expect(unitSymbols.value, UnitSymbolStyle.icons);
    expect(newsOnMap.value, isFalse);
    expect(panelOpen.value, isFalse);
    expect(startSpeed.value, 240);
    expect(find.text('Account'), findsNothing); // no online game

    await tap(tester, find.text('Reset the settings'));
    await tap(tester, find.text('Cancel'));
    expect(startSpeed.value, 240);
    await tap(tester, find.text('Reset the settings'));
    await tap(tester, find.text('Reset'));
    expect(themeMode.value, ThemeMode.system);
    expect(movingWelcome.value, isTrue);
    expect(unitSymbols.value, UnitSymbolStyle.military);
    expect(newsOnMap.value, isTrue);
    expect(panelOpen.value, isTrue);
    expect(startSpeed.value, 24);
  });

  testWidgets('the account: who is signed in, and out', (tester) async {
    final account = ForumAccount(email: 'me@example.org');
    await tester.pumpWidget(
      MaterialApp(home: SettingsScreen(account: account)),
    );
    await tap(tester, find.text('Sign out'));
    expect(account.email, isNull);
    expect(find.text('me@example.org'), findsNothing);
    expect(find.text('Create an account'), findsOneWidget);
  });

  testWidgets('fits a phone', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(account: ForumAccount(email: 'me@example.org')),
      ),
    );
    expect(tester.takeException(), isNull); // nothing overflows
  });

  testWidgets('from a running game: it waits, keys do nothing, then it goes '
      'on; the news setting counts', (tester) async {
    final games = MemoryGames();
    final open = await tester.runAsync(() => newTestGame(games));
    await tester.pumpWidget(
      MaterialApp(
        home: MapScreen(open: open!, games: games),
      ),
    );
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    expect(find.byType(EventToasts), findsOneWidget);
    game.togglePause();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    expect(game.paused, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(game.paused, isTrue);
    newsOnMap.value = false;

    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(game.paused, isFalse);
    expect(find.byType(EventToasts), findsNothing);
  });

  test('a saved start speed: only one on offer', () {
    expect(startSpeedOf(1440), 1440);
    expect(startSpeedOf(1000), 24);
    expect(startSpeedOf(null), 24);
    // Saved by an older version, whose 1 was 24 times real time.
    expect(startSpeedOf(null, old: 10), 240);
    expect(startSpeedOf(1, old: 10), 1);
  });
}
