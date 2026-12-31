import 'package:engine/engine.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/history_sheet.dart';
import 'package:openprovinces/game/local_games.dart';
import 'package:openprovinces/game/open_game.dart';
import 'package:openprovinces/game/victory_window.dart';
import 'package:openprovinces/map/map_screen.dart';
import 'package:openprovinces/map/map_view.dart';

/// The end of a match, on the game screen.
void main() {
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  /// [state] with every city of Eastholm (p2) given to Westmark (p1), but
  /// not its army.
  GameState conquered(GameState state) => state.copyWith(
    provinces: {
      for (final MapEntry(:key, :value) in state.provinces.entries)
        key: value.ownerId == 'p2'
            ? ProvinceState(ownerId: 'p1', morale: 100)
            : value,
    },
  );

  /// Without Eastholm's armies.
  GameState disarmed(GameState state) => state.copyWith(
    armies: [
      for (final a in state.armies)
        if (a.ownerId == 'p1') a,
    ],
  );

  /// The game screen with a new game changed by [change], played by
  /// [playerId], paused.
  Future<void> open(
    WidgetTester tester,
    GameState Function(GameState) change, {
    String playerId = 'p1',
  }) async {
    final games = MemoryGames();
    // Real file reading (the map) never finishes on the tests' fake clock.
    final made = await tester.runAsync(() => newTestGame(games));
    final (:map, :game, :backend) = made!;
    await tester.pumpWidget(
      MaterialApp(
        home: MapScreen(
          open: (
            map: map,
            game: (
              gameId: game.gameId,
              state: change(game.state),
              playerId: playerId,
              mapAsset: game.mapAsset,
            ),
            backend: backend,
          ),
          games: games,
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('the last enemy falls: the window opens once, the clock stops, '
      'orders are refused', (tester) async {
    await open(tester, (s) => disarmed(conquered(s)));
    expect(find.byType(VictoryWindow), findsNothing); // paused: not yet
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    game.togglePause();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(find.text('Victory'), findsOneWidget);
    expect(find.textContaining('defeated every other nation'), findsOneWidget);
    expect(find.text('Defeated'), findsOneWidget); // Eastholm's line

    await tester.tap(find.text('Look around'));
    await settle(tester);
    expect(find.byType(VictoryWindow), findsNothing);
    final time = game.state.gameTime;
    await tester.pump(const Duration(seconds: 2));
    expect(game.state.gameTime, time);

    // An order: a note, and nothing else.
    game.clickOn(province: game.map.province('A'));
    final armies = game.state.armies.length;
    game.raiseArmyFromSelected(1000);
    await settle(tester);
    expect(game.state.armies, hasLength(armies));
    expect(find.textContaining('no more orders'), findsOneWidget);

    // No pause nor speed any more, but the window again.
    expect(find.byTooltip('Pause (Space)'), findsNothing);
    await tester.tap(find.text('Match over'));
    await settle(tester);
    await tester.tap(find.text('History'));
    await settle(tester);
    expect(find.byType(HistorySheet), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
  });

  testWidgets('opened once it is over: the loser sees it at once', (
    tester,
  ) async {
    await open(
      tester,
      (s) => s.copyWith(
        victory: Victory('p1', VictoryCondition.allCapitals, s.gameTime),
      ),
      playerId: 'p2',
    );
    expect(find.text('Defeat'), findsOneWidget);
    expect(
      find.text('Westmark held all capitals for a story day.'),
      findsOneWidget,
    );
  });

  testWidgets('a victory near: who, and the real time left', (tester) async {
    await open(
      tester,
      (s) => conquered(s).copyWith(
        claims: [VictoryClaim('p1', VictoryCondition.allCapitals, s.gameTime)],
      ),
    );
    // A story day at 1× is an hour.
    expect(find.textContaining('Westmark wins in 1'), findsOneWidget);
    expect(tester.takeException(), isNull); // there is room for it
  });

  test('nobody left: nobody won', () {
    final victory = Victory(
      null,
      VictoryCondition.enemiesDefeated,
      DateTime.utc(1914, 6, 2),
    );
    expect(victoryTitle(victory, 'p1'), 'Nobody won');
  });
}
