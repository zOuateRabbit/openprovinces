import 'package:engine/engine.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/local_games.dart';
import 'package:openprovinces/game/open_game.dart';
import 'package:openprovinces/home/new_game_screen.dart';

void main() {
  // An asset read in one test would wait for that test's clock in the next.
  setUp(rootBundle.clear);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 1));
  }

  /// Opens the screen, in a window of [size]; gives what it returned, once
  /// closed.
  Future<List<NewGameSetup?>> open(
    WidgetTester tester, {
    Size size = const Size(800, 1200),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final answers = <NewGameSetup?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answers.add(await showNewGame(context)),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await settle(tester);
    return answers;
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('Start at once: Westmark, one gauge, all capitals', (
    tester,
  ) async {
    final answers = await open(tester);
    expect(find.text('Your gauge'), findsNothing);
    expect(find.text('Share of the provinces'), findsNothing);
    expect(find.text('Share of the points'), findsNothing);
    await tap(tester, 'Start');
    await settle(tester);
    final setup = answers.single!;
    expect(setup.playerId, 'p1');
    expect(setup.speed, 24);
    expect(setup.gauge, isNull);
    expect(setup.victory.allCapitals, isTrue);
    expect(setup.victory.provincePercent, isNull);
    expect(setup.victory.pointsPercent, isNull);
  });

  testWidgets('everything chosen, on a phone', (tester) async {
    final answers = await open(tester, size: const Size(360, 640));
    await tap(tester, 'Eastholm');
    expect(find.text('1 story day every hour'), findsOneWidget); // 24×
    await tap(tester, '1×, real time');
    await tap(tester, 'Each nation its own');
    expect(find.text('Westmark has the other one.'), findsOneWidget);
    await tap(tester, 'Wide');
    await tap(tester, 'Hold all capitals');
    await tap(tester, 'Hold a share of the provinces');
    expect(
      find.text('4 of the 5 provinces, held for a story day'),
      findsOneWidget,
    );
    await tap(tester, '60 %');
    expect(find.textContaining('3 of the 5 provinces'), findsOneWidget);
    await tap(tester, 'Hold a share of the points');
    expect(find.text('Share of the points'), findsOneWidget);
    await tap(tester, 'Start');
    await settle(tester);
    final setup = answers.single!;
    expect(setup.playerId, 'p2');
    expect(setup.speed, 1);
    expect(setup.gauge, RailGauge.wide);
    expect(setup.victory.allCapitals, isFalse);
    expect(setup.victory.provincePercent, 60);
    expect(setup.victory.pointsPercent, 70);
  });

  testWidgets('going back starts nothing', (tester) async {
    final answers = await open(tester);
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(answers, [null]);
  });

  testWidgets('the game follows the choices', (tester) async {
    final open = await tester.runAsync(
      () => newTestGame(
        MemoryGames(),
        const NewGameSetup(
          playerId: 'p2',
          speed: 240,
          gauge: RailGauge.wide,
          victory: VictoryRules(allCapitals: false, provincePercent: 60),
        ),
      ),
    );
    final (:gameId, :state, :playerId, :mapAsset) = open!.game;
    expect(playerId, 'p2');
    expect(state.settings.speed, 240);
    final [westmark, eastholm] = state.players;
    expect((westmark.isBot, eastholm.isBot), (true, false));
    expect(westmark.gauge, RailGauge.standard); // the bot: the other one
    expect(eastholm.gauge, RailGauge.wide);
    expect(state.settings.victory.allCapitals, isFalse);
    expect(state.settings.victory.provincePercent, 60);

    // The bot plays Westmark: its orders come as time goes.
    final later = advanceWithBots(state, open.map, const Duration(days: 2));
    expect(later.provinces['A'], isNot(same(state.provinces['A'])));
    expect(later.provinces['A']!.buildings.length, greaterThan(1));
  });
}
