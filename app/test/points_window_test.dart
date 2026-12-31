import 'package:engine/engine.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/local_games.dart';
import 'package:openprovinces/game/open_game.dart';
import 'package:openprovinces/game/points_window.dart';
import 'package:openprovinces/map/map_screen.dart';

void main() {
  // An asset read in one test would wait for that test's clock in the next.
  setUp(rootBundle.clear);

  test('points and shares as text', () {
    expect(formatPoints(45), '45');
    expect(formatPoints(10.5), '10.5');
    expect(formatShare(44.776), '44.7 %');
    expect(formatShare(69.99), '69.9 %'); // not 70 yet
    expect(formatShare(70), '70 %');
  });

  /// A new game as [setup] says, on its screen, with the points open.
  Future<void> open(
    WidgetTester tester, {
    NewGameSetup setup = const NewGameSetup(),
  }) async {
    final games = MemoryGames();
    final made = await tester.runAsync(() => newTestGame(games, setup));
    await tester.pumpWidget(
      MaterialApp(
        home: MapScreen(open: made!, games: games),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('44 %'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PointsWindow), findsOneWidget);
  }

  testWidgets('the bar has our share; a click shows every nation', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('45 · 44.7 %'), findsNWidgets(2)); // both nations
    expect(
      find.text('Cities 20 · capitals 10 · buildings 2 · men 10.5 · guns 2.5'),
      findsNWidgets(2),
    );
    expect(find.text('Neutral cities'), findsOneWidget);
    expect(find.text('10.5 · 10.4 %'), findsOneWidget);
    expect(find.textContaining("points don't win"), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pump(); // it starts to close
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PointsWindow), findsNothing);
  });

  testWidgets('when points win, it says how many', (tester) async {
    await open(
      tester,
      setup: const NewGameSetup(
        speed: 240,
        victory: VictoryRules(pointsPercent: 70),
      ),
    );
    expect(find.text('240×'), findsOneWidget); // the game opens at its pace
    expect(
      find.text('Holding 70 % of the points for a story day wins the match.'),
      findsOneWidget,
    );
  });
}
