import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/forum/forum_screen.dart';
import 'package:openprovinces/game/local_games.dart';
import 'package:openprovinces/home/game_card.dart';
import 'package:openprovinces/home/home_screen.dart';
import 'package:openprovinces/map/map_view.dart';
import 'package:openprovinces/online/account.dart';
import 'package:openprovinces/settings.dart';
import 'package:openprovinces/settings_screen.dart';
import 'package:openprovinces/welcome/staff_map.dart';
import 'package:openprovinces/welcome/welcome_screen.dart';
import 'package:openprovinces/wiki/wiki_screen.dart';

import 'fake_forum.dart';

void main() {
  // An asset read in one test would wait for that test's clock in the next.
  setUp(rootBundle.clear);
  setUp(resetSettings);
  tearDownAll(resetSettings);

  /// Lets real file reading (the maps) finish, then the screens settle.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> open(
    WidgetTester tester, {
    Future<LocalGames> Function()? games,
    OnlineAccount? account,
    Size size = const Size(1400, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final kept = MemoryGames();
    await tester.pumpWidget(
      MaterialApp(
        home: WelcomeScreen(
          openGames: games ?? () async => kept,
          openAccount: () => account,
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('a new game, then back: Continue, also on the games page', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Continue'), findsNothing);
    await tester.tap(find.text('New game'));
    await settle(tester);
    await tester.tap(find.text('Start'));
    await settle(tester);
    tester.widget<MapView>(find.byType(MapView)).game.togglePause();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byTooltip('Home'));
    await settle(tester);

    expect(find.textContaining('Westmark · 1 June 1914'), findsOneWidget);
    // The games page shows the same games.
    await tester.tap(find.text('My games'));
    await settle(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(GameCard), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await settle(tester);

    await tester.tap(find.text('Continue'));
    await settle(tester);
    expect(find.byType(MapView), findsOneWidget);
  });

  testWidgets('its pages open', (tester) async {
    await open(tester, account: ForumAccount());
    for (final (button, page) in [
      ('How to play', WikiScreen),
      ('Wiki', WikiScreen),
      ('Forum', ForumScreen),
      ('Settings', SettingsScreen),
    ]) {
      await tester.tap(find.text(button));
      await settle(tester);
      expect(find.byType(page), findsOneWidget, reason: button);
      await tester.tap(find.byType(BackButton));
      await settle(tester);
    }
  });

  testWidgets('no online game in this build: no forum', (tester) async {
    await open(tester);
    expect(find.text('Forum'), findsNothing);
  });

  testWidgets("the saves folder can't be used: said, here and on the games "
      'page', (tester) async {
    await open(tester, games: () async => throw StateError('no folder'));
    expect(find.textContaining('no folder'), findsOneWidget);
    await tester.tap(find.text('My games'));
    await settle(tester);
    expect(find.textContaining('no folder'), findsOneWidget);
  });

  testWidgets('the map stands still if the player, or the system, asks', (
    tester,
  ) async {
    await open(tester);
    bool moving() => tester.widget<StaffMap>(find.byType(StaffMap)).moving;
    expect(moving(), isTrue);
    expect(tester.hasRunningAnimations, isTrue);
    movingWelcome.value = false;
    await tester.pump();
    expect(moving(), isFalse);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('fits a phone, upright or not', (tester) async {
    for (final size in [const Size(360, 740), const Size(740, 360)]) {
      await open(tester, size: size, account: ForumAccount());
      expect(tester.takeException(), isNull); // nothing overflows
    }
  });
}
