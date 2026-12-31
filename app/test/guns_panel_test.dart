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

  testWidgets('the gun target: + starts a gun at once, − lowers it', (
    tester,
  ) async {
    final game = await openCity(tester);
    expect(find.text('GUNS'), findsOneWidget);
    expect(find.text('In the city: 0'), findsOneWidget);
    expect(
      find.text(
        'Its factory makes guns while it has fewer: '
        '2k money · 3k materials · 12h a gun.',
      ),
      findsOneWidget,
    );
    final fewer = find.ancestor(
      of: find.byIcon(Icons.remove),
      matching: find.byType(IconButton),
    );
    expect(tester.widget<IconButton>(fewer).onPressed, isNull); // at 0

    await tester.ensureVisible(find.byTooltip('More guns'));
    await tester.tap(find.byTooltip('More guns'));
    await tester.pump();
    await tester.tap(find.byTooltip('More guns'));
    await tester.pump();
    expect(game.state.provinces['B']!.targetGuns, 2);
    expect(game.state.provinces['B']!.makingGun, isNotNull);
    expect(find.textContaining('Making a gun · 0 %, 12h left'), findsOneWidget);

    await tester.tap(find.byTooltip('Fewer guns'));
    await tester.pump();
    expect(game.state.provinces['B']!.targetGuns, 1);
  });

  test('the factory gives a gun every 12h, then faster', () {
    expect(effectAt(Building.factory, 1, Terrain.plains), 'a gun every 12h');
    expect(effectAt(Building.factory, 2, Terrain.plains), 'a gun every 6h');
    expect(effectAt(Building.factory, 3, Terrain.plains), 'a gun every 3h');
  });

  test('the event: the city has its guns', () {
    final state = withFactory();
    expect(
      eventText(state, map, GunTargetReached(state.gameTime, 'B', 'p1', 4)),
      'Northwood has its 4 guns',
    );
  });
}
