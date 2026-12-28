import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/game_controller.dart';
import 'package:openprovinces/game/history_sheet.dart';
import 'package:openprovinces/game/line_chart.dart';

void main() {
  late GameMap map;

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  /// A game two days and a half in: three snapshots per player.
  GameState twoDaysIn() => advance(
    newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
    ),
    map,
    const Duration(days: 2, hours: 12),
  );

  /// A page with a button that opens the History.
  Future<GameController> openHistory(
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
              onPressed: () => showHistory(context, game),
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

  /// [playerId]'s last snapshot in [state].
  PlayerDay last(GameState state, String playerId) =>
      state.history.lastWhere((d) => d.playerId == playerId);

  testWidgets('men in armies at first; a chip picks another measure', (
    tester,
  ) async {
    final state = twoDaysIn();
    await openHistory(tester, state);
    expect(find.text('History'), findsOneWidget);
    expect(find.byType(LineChart), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(7));
    // The legend: each player's men in armies at the last snapshot.
    expect(
      find.text(
        'Westmark: ${HistoryMeasure.armyMen.format(last(state, 'p1').armyMen.toDouble())}',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Provinces'));
    await tester.pump();
    expect(
      find.text('Eastholm: ${last(state, 'p2').provinces}'),
      findsOneWidget,
    );
  });

  testWidgets('hovering the chart shows a day; Esc closes it', (tester) async {
    await openHistory(tester, twoDaysIn());
    final chart = tester.getRect(find.byType(LineChart));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: chart.center);
    await mouse.moveTo(chart.centerRight - const Offset(5, 0));
    await tester.pump();
    // The tip: the last snapshot's date, then a line per player.
    expect(find.text('3 Jun, 00:00'), findsWidgets);
    expect(find.textContaining('Westmark: '), findsNWidgets(2));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('History'), findsNothing);
  });
}
