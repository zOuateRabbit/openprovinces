import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/building_status.dart';
import 'package:openprovinces/game/city_orders.dart';
import 'package:openprovinces/game/events_list.dart';
import 'package:openprovinces/game/game_controller.dart';

void main() {
  late GameMap map;

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  /// Westmark (p1) owns A and Northwood (B), with a factory there.
  GameState withFactory() {
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
      extraOwners: {'B': 'p1'},
    );
    return state.copyWith(
      provinces: {
        ...state.provinces,
        'B': state.provinces['B']!.copyWith(levels: {Building.factory: 1}),
      },
    );
  }

  /// Northwood's city orders.
  Future<GameController> openCity(WidgetTester tester) async {
    final game = GameController(
      map: map,
      playerId: 'p1',
      state: withFactory(),
      vsync: const TestVSync(),
      paused: true,
    );
    addTearDown(game.dispose);
    game.clickOn(province: map.province('B'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: game,
              builder: (context, _) => CityOrders(game: game, provinceId: 'B'),
            ),
          ),
        ),
      ),
    );
    return game;
  }

  testWidgets('order 2 guns: paid, made, then a queued order', (tester) async {
    final game = await openCity(tester);
    expect(find.text('GUNS'), findsOneWidget);
    expect(find.text('In the city: 0'), findsOneWidget);
    expect(find.text('Make 1 gun'), findsOneWidget);

    await tester.tap(find.byTooltip('More guns'));
    await tester.pump();
    expect(find.text('4k money · 6k materials · 1d 0h'), findsOneWidget);
    await tester.ensureVisible(find.text('Make 2 guns'));
    await tester.tap(find.text('Make 2 guns'));
    await tester.pump();
    expect(game.state.provinces['B']!.gunBatch!.guns, 2);
    expect(find.textContaining('Making 2 guns · 0 %'), findsOneWidget);

    // Busy: the next order is queued.
    await tester.ensureVisible(find.text('Queue 2 guns'));
    await tester.tap(find.text('Queue 2 guns'));
    await tester.pump();
    expect(find.text('1. 2 guns'), findsOneWidget);
  });

  test('the factory gives a gun every 12h, then faster', () {
    expect(effectAt(Building.factory, 1), 'a gun every 12h');
    expect(effectAt(Building.factory, 2), 'a gun every 8h');
  });

  test('the event: made 4 guns', () {
    final state = withFactory();
    expect(
      eventText(state, map, GunsMade(state.gameTime, 'B', 'p1', 4)),
      'Westmark made 4 guns in Northwood',
    );
  });
}
