import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Canvas, ImageByteFormat, PictureRecorder;

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/building_status.dart';
import 'package:openprovinces/game/city_orders.dart';
import 'package:openprovinces/game/game_controller.dart';
import 'package:openprovinces/game/resource_bar.dart';
import 'package:openprovinces/map/details.dart';
import 'package:openprovinces/map/map_painter.dart';

void main() {
  late GameMap map;

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  /// Westmark (p1) owns A and Northwood (B), with a railway station there.
  /// Eastholm's track is of [enemyGauge], Westmark's standard.
  GameState withStation({
    Map<String, Railway> railways = const {},
    RailGauge enemyGauge = RailGauge.standard,
  }) {
    final state = newGame(
      map: map,
      players: [
        const Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E', gauge: enemyGauge),
      ],
      start: DateTime.utc(1914, 6, 1),
      extraOwners: {'B': 'p1'},
    );
    return state.copyWith(
      railways: railways,
      stocks: {
        'p1': {for (final r in Resource.values) r: 100000.0},
      },
      provinces: {
        ...state.provinces,
        'B': state.provinces['B']!.copyWith(
          levels: {Building.railwayStation: 1},
        ),
      },
    );
  }

  GameController controller(GameState state) {
    final game = GameController(
      map: map,
      playerId: 'p1',
      state: state,
      vsync: const TestVSync(),
      paused: true,
    );
    addTearDown(game.dispose);
    return game;
  }

  /// Shows the orders of [city], selected in [game].
  Future<void> open(WidgetTester tester, GameController game, String city) {
    game.clickOn(province: map.province(city));
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: game,
              builder: (context, _) =>
                  CityOrders(key: ValueKey(city), game: game, provinceId: city),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('linked by rail to the capital, or not: what it gives', (
    tester,
  ) async {
    final all = [KmSpan(0, map.road('r1').length)]; // Westmark–Northwood
    await open(tester, controller(withStation()), 'B');
    expect(find.textContaining('Not linked to Westmark'), findsOneWidget);

    final linked = withStation(railways: {'r1': Railway(working: all)});
    await open(tester, controller(linked), 'B');
    expect(
      find.text('Linked to Westmark by rail: +25 % production'),
      findsOneWidget,
    );
    await open(tester, controller(linked), 'A');
    expect(find.text('1 city linked by rail: +5 % production'), findsOneWidget);
  });

  test('changing trains on the way: half, and why', () {
    // Westmark to Northwood standard, on to Midvale wide.
    Railway whole(String id, {bool wide = false}) {
      final all = [KmSpan(0, map.road(id).length)];
      return Railway(working: all, wide: wide ? all : const []);
    }

    final start = withStation(
      railways: {'r1': whole('r1'), 'r4': whole('r4', wide: true)},
    );
    final state = start.copyWith(
      provinces: {
        ...start.provinces,
        'C': ProvinceState(ownerId: 'p1', morale: 100),
      },
    );
    expect(
      railLinkLine(state, map, 'C'),
      'Linked to Westmark by rail: +12.5 % production, halved by the change '
      'of gauge on the way',
    );
    expect(
      railLinkLine(state, map, 'A'),
      '2 cities linked by rail: +7.5 % production',
    );
  });

  testWidgets('track of the other gauge: keep it or convert it, even while '
      'the station is off', (tester) async {
    final r4 = Railway(
      damaged: const [KmSpan(0, 12)],
      wide: const [KmSpan(0, 12)],
    );
    // Northwood holds its half of the road at least.
    final state = setRailwaysPaused(
      withRoadControl(
        withStation(railways: {'r4': r4}, enemyGauge: RailGauge.wide),
        map,
      ),
      'p1',
      'B',
      true,
    );
    final km = stationWork(state, map, 'B')!.otherGaugeKm;
    expect(km, greaterThan(0));
    final game = controller(state);
    await open(tester, game, 'B');
    expect(
      find.text('${km.toStringAsFixed(1)} km of wide track, yours is standard'),
      findsOneWidget,
    );
    expect(find.textContaining('Only repaired'), findsOneWidget);
    expect(find.textContaining(conversionCostText(km)), findsOneWidget);

    await tester.tap(find.text('Convert'));
    await tester.pump(const Duration(milliseconds: 300));
    final province = game.state.provinces['B']!;
    expect((province.convertsTrack, province.railwaysPaused), (true, true));
    expect(find.textContaining('Made standard, for'), findsOneWidget);
  });

  test('what converting costs, in words', () {
    expect(conversionCostText(12), '4.2k money, 6k materials');
  });

  testWidgets('the station\'s switch pauses it and says what it does', (
    tester,
  ) async {
    final game = controller(withStation());
    await open(tester, game, 'A'); // no station there
    expect(find.text('Railways'), findsNothing);

    await open(tester, game, 'B');
    expect(find.text('Convert'), findsNothing); // nothing to choose
    final roads = map.roadsOf('B').length;
    expect(find.textContaining('Laying track on $roads road'), findsOneWidget);
    await tester.tap(find.text('Railways'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(game.state.provinces['B']!.railwaysPaused, isTrue);
    expect(find.text('Paused: no track laid or repaired'), findsOneWidget);
  });

  test('what a station does, in words', () {
    String line(StationWork work, int repairing, int converting, int laying) =>
        stationLine((
          work: work,
          repairing: repairing,
          converting: converting,
          laying: laying,
          otherGaugeKm: 0,
        ));
    expect(
      line(StationWork.working, 1, 0, 2),
      'Repairing track on 1 road, laying track on 2 roads · '
      '10.5k money, 15k materials a day',
    );
    expect(
      line(StationWork.working, 0, 1, 0),
      'Converting track on 1 road · 3.5k money, 5k materials a day',
    );
    expect(
      line(StationWork.waiting, 0, 0, 1),
      'Waiting: it leaves 5k money and materials in your stock',
    );
  });

  test('its cost is in the resource tooltip', () {
    final parts = perDayParts(withStation(), map, 'p1');
    final roads = map.roadsOf('B').length;
    for (final (r, perRoad) in [
      (Resource.money, 3500.0),
      (Resource.materials, 5000.0),
    ]) {
      expect(
        parts[r]!.singleWhere((p) => p.label == 'Railways').amount,
        -perRoad * roads,
      );
    }
  });

  testWidgets('hovering a road tells its track', (tester) async {
    Future<void> show(
      Railway railway, [
      RailGauge enemyGauge = RailGauge.standard,
    ]) => tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: DetailLines(
            map: map,
            state: withStation(
              railways: {'r4': railway},
              enemyGauge: enemyGauge,
            ),
            item: map.road('r4'),
          ),
        ),
      ),
    );
    await show(
      Railway(working: const [KmSpan(0, 5)], damaged: const [KmSpan(5, 7.5)]),
    );
    expect(
      find.text('Railway: 5.0 of 15.0 km, 2.5 km damaged'),
      findsOneWidget,
    );
    await show(Railway(working: const [KmSpan(0, 15)]));
    expect(find.text('Railway: all along'), findsOneWidget);

    // Its gauge too, when nations have different ones.
    await show(Railway(working: const [KmSpan(0, 15)]), RailGauge.wide);
    expect(find.text('Railway: all along · standard'), findsOneWidget);
    await show(
      Railway(working: const [KmSpan(0, 15)], wide: const [KmSpan(10, 15)]),
      RailGauge.wide,
    );
    expect(
      find.text('Railway: all along · 5.0 km wide, 10.0 km standard'),
      findsOneWidget,
    );
  });

  testWidgets('track and damaged track paint, light and dark', (tester) async {
    final r1 = map.road('r1');
    final state = withStation(
      railways: {
        'r1': Railway(working: [KmSpan(0, r1.length)]),
        'r4': Railway(
          working: const [KmSpan(0, 6)],
          damaged: const [KmSpan(6, 12)],
        ),
        // Of the other gauge, half of it damaged.
        'r2': Railway(
          working: const [KmSpan(0, 7.5)],
          damaged: const [KmSpan(7.5, 15)],
          wide: const [KmSpan(3, 15)],
        ),
      },
      enemyGauge: RailGauge.wide,
    );
    final transform = TransformationController();
    addTearDown(transform.dispose);
    for (final dark in [false, true]) {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder)
        ..drawColor(dark ? Colors.black : Colors.white, BlendMode.src);
      MapPainter(
        map,
        state,
        transform,
        playerId: 'p1',
        dark: dark,
      ).paint(canvas, const Size(1000, 700));
      final picture = recorder.endRecording();
      // To look at it: RAILWAY_PICTURES=<folder>.
      if (Platform.environment['RAILWAY_PICTURES'] case final folder?) {
        await tester.runAsync(() async {
          final image = await picture.toImage(1000, 700);
          final png = await image.toByteData(format: ImageByteFormat.png);
          File('$folder/railways_${dark ? 'dark' : 'light'}.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
          image.dispose();
        });
      }
      picture.dispose();
    }
  });
}
