import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/battle_report.dart';
import 'package:openprovinces/game/game_controller.dart';

void main() {
  late GameMap map;

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  /// A game where Westmark's army has fought a 3,000-man Eastholm army in
  /// Midvale for [fought].
  GameState fightFor(Duration fought) {
    var state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
    );
    state = state.copyWith(
      armies: [
        for (final a in state.armies) a.id == 'army-1' ? a.enterCity('C') : a,
        Army(
          id: 'army-9',
          name: 'Test Army',
          ownerId: 'p2',
          units: const {'infantry': 3000},
          provinceId: 'C',
        ),
      ],
    );
    return advance(advance(state, map, Duration.zero), map, fought);
  }

  /// A page with a button that opens battle 1's report.
  Future<GameController> openReport(
    WidgetTester tester,
    GameState state,
  ) async {
    final game = GameController(
      map: map,
      playerId: 'p1',
      state: state,
      vsync: const TestVSync(),
      paused: true,
    );
    addTearDown(game.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showBattleReport(context, game, 1),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return game;
  }

  testWidgets('a running battle: title, sides, chart; Esc closes it', (
    tester,
  ) async {
    await openReport(tester, fightFor(const Duration(hours: 5)));
    expect(find.text('Battle of Midvale'), findsOneWidget);
    expect(find.textContaining('5h so far'), findsOneWidget);
    expect(find.text('Westmark'), findsOneWidget);
    expect(find.text('Eastholm'), findsOneWidget);
    expect(find.byType(BattleChart), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Battle of Midvale'), findsNothing);
  });

  testWidgets('a click on the map beside it closes it', (tester) async {
    await openReport(tester, fightFor(const Duration(hours: 5)));
    expect(find.text('Battle of Midvale'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10)); // in the margin
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Battle of Midvale'), findsNothing);
  });

  testWidgets('a finished battle: who won; hovering shows a row', (
    tester,
  ) async {
    await openReport(tester, fightFor(const Duration(days: 5)));
    expect(find.textContaining('Westmark won'), findsOneWidget);

    final chart = tester.getRect(find.byType(BattleChart));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: chart.center);
    await mouse.moveTo(chart.centerLeft + const Offset(50, 0));
    await tester.pump();
    // The tip: the time since the start, then the sides' men.
    expect(find.textContaining('Westmark: '), findsOneWidget);
  });
}
