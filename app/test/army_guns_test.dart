import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/game_controller.dart';
import 'package:openprovinces/game/side_panel.dart';

void main() {
  late GameMap map;

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  /// Westmark (p1) with [guns] guns in its capital A, where army-1 stands.
  GameState withGuns(int guns) {
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
    );
    return state.copyWith(
      provinces: {
        ...state.provinces,
        'A': state.provinces['A']!.copyWith(guns: guns),
      },
    );
  }

  /// The army's gun count in its details, reading [text].
  Finder gunsShown(String text) =>
      find.descendant(of: find.byTooltip('Guns'), matching: find.text(text));

  /// The side panel, with army-1 selected.
  Future<GameController> openArmy(WidgetTester tester, GameState state) async {
    final game = GameController(
      map: map,
      playerId: 'p1',
      state: state,
      vsync: const TestVSync(),
      paused: true,
    );
    addTearDown(game.dispose);
    game.clickOn(army: state.armies.firstWhere((a) => a.id == 'army-1'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: SidePanel.width,
            child: ListenableBuilder(
              listenable: game,
              builder: (context, _) => SidePanel(game: game),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    return game;
  }

  testWidgets('take guns from the city, then leave some', (tester) async {
    final game = await openArmy(tester, withGuns(3));
    expect(find.text('Take guns from the city:'), findsOneWidget);
    // The slider starts about half way: 2 of 3.
    await tester.ensureVisible(find.text('Take 2 guns'));
    await tester.tap(find.text('Take 2 guns'));
    await tester.pump();
    expect(game.selectedArmy!.guns, 2);
    expect(game.state.provinces['A']!.guns, 1);
    expect(gunsShown('2'), findsOneWidget); // in its details

    // Two guns: the picker starts at 1.
    await tester.ensureVisible(find.text('Leave 1 gun'));
    await tester.tap(find.text('Leave 1 gun'));
    await tester.pump();
    expect(game.selectedArmy!.guns, 1);
    expect(gunsShown('1'), findsOneWidget);
  });

  testWidgets('no gun pickers without guns', (tester) async {
    await openArmy(tester, withGuns(0));
    expect(find.text('Take guns from the city:'), findsNothing);
    expect(find.text('Leave guns in the city:'), findsNothing);
  });
}
