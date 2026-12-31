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

  Army army(String id, int men, {String city = 'A', double morale = 100}) =>
      Army(
        id: id,
        name: 'Army $id',
        ownerId: 'p1',
        units: {'infantry': men},
        provinceId: city,
        morale: morale,
      );

  /// The side panel, with a and b in Westmark, c in Northwood.
  Future<GameController> open(WidgetTester tester) async {
    final game = GameController(
      map: map,
      playerId: 'p1',
      state:
          newGame(
            map: map,
            players: const [
              Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
              Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
            ],
            start: DateTime.utc(1914, 6, 1),
            extraOwners: {'B': 'p1'},
          ).copyWith(
            armies: [
              army('a', 2000, morale: 40),
              army('b', 6000, morale: 80),
              army('c', 1000, city: 'B'),
            ],
          ),
      vsync: const TestVSync(),
      paused: true,
    );
    addTearDown(game.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: game,
            builder: (context, _) => SidePanel(game: game),
          ),
        ),
      ),
    );
    return game;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('a group: tick two of three, merge them, the result selected', (
    tester,
  ) async {
    final game = await open(tester);
    game.clickOnGroup(game.state.armies);
    await settle(tester);

    // None ticked: all of them, and one is elsewhere.
    expect(find.text('They are not in the same place'), findsOneWidget);
    final all = find.widgetWithText(OutlinedButton, 'Merge all');
    expect(tester.widget<OutlinedButton>(all).onPressed, isNull);

    await tester.tap(find.byType(Checkbox).at(0));
    await tester.pump();
    expect(find.text('It takes two armies to merge'), findsOneWidget);
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    expect(find.text('→ Army b: 8k men, morale 70'), findsOneWidget);

    await tester.tap(find.text('Merge ticked (2)'));
    await settle(tester);
    expect(game.state.armies.map((a) => a.id), ['b', 'c']);
    expect(game.selectedArmy!.id, 'b');
  });

  testWidgets('one army: merge with the one next to it', (tester) async {
    final game = await open(tester);
    game.clickOn(army: game.state.armies.first);
    await settle(tester);
    expect(find.text('Merge with an army here:'), findsOneWidget);
    expect(find.text('Army c (1k)'), findsNothing); // in Northwood
    final button = find.text('Army b (6k)');
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await settle(tester);
    expect(game.selectedArmy!.id, 'b');
    expect(game.selectedArmy!.units, {'infantry': 8000});
    expect(find.text('Merge with an army here:'), findsNothing);
  });
}
