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

  /// Westmark (p1) owns A and Northwood (B), with a farm at [farm] there.
  GameState withFarm(int farm) {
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
        'B': state.provinces['B']!.copyWith(levels: {Building.farm: farm}),
      },
    );
  }

  /// Northwood's city orders, with its farm picked.
  Future<GameController> openFarm(WidgetTester tester, GameState state) async {
    final game = GameController(
      map: map,
      playerId: 'p1',
      state: state,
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
    // (Its tooltip names its level: "Farm 3".)
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is BuildingIcon && w.building == Building.farm,
      ),
    );
    await tester.pump();
    return game;
  }

  testWidgets('a farm at level 1: what it gives, then Build level 2', (
    tester,
  ) async {
    final game = await openFarm(tester, withFarm(1));
    expect(find.text('Farm, level 1 of 3: working'), findsOneWidget);
    expect(find.text('Gives +50 % food'), findsOneWidget);
    expect(find.text('Level 2: +75 % food'), findsOneWidget);
    expect(find.text('20k money · 10k materials · 2d 0h'), findsOneWidget);

    await tester.tap(find.text('Build level 2'));
    await tester.pump();
    expect(game.state.provinces['B']!.construction!.level, 2);
    expect(find.text('Farm: building level 2'), findsOneWidget);
  });

  testWidgets('a farm at level 3: at its top level, no order', (tester) async {
    await openFarm(tester, withFarm(3));
    expect(find.text('Farm, level 3 of 3: working'), findsOneWidget);
    expect(find.text('Gives +87.5 % food'), findsOneWidget);
    expect(find.text('At its top level.'), findsOneWidget);
    expect(find.textContaining('Build'), findsNothing);
  });

  test('effects and names by level', () {
    expect(
      effectAt(Building.fortress, 3, Terrain.plains),
      '+35 % city defence',
    );
    expect(effectAt(Building.recruitmentOffice, 1, Terrain.plains), isNull);
    expect(
      effectAt(Building.mine, 1, Terrain.hills),
      '+60 % materials (hills)',
    );
    expect(
      effectAt(Building.sawmill, 2, Terrain.forest),
      '+112.5 % materials (forest)',
    );
    expect(buildingWithLevel('Farm', Building.farm, 1), 'Farm');
    expect(buildingWithLevel('Farm', Building.farm, 2), 'Farm 2');
  });

  test("a level's event: built the farm's level 2", () {
    final state = withFarm(1);
    final built = BuildingFinished(
      state.gameTime,
      'B',
      'p1',
      Building.farm,
      level: 2,
    );
    expect(
      eventText(state, map, built),
      "Westmark built the farm's level 2 in Northwood",
    );
  });
}
