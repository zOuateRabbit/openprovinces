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
  GameState withStation({Map<String, Railway> railways = const {}}) {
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

  testWidgets('the station\'s switch pauses it and says what it does', (
    tester,
  ) async {
    final game = GameController(
      map: map,
      playerId: 'p1',
      state: withStation(),
      vsync: const TestVSync(),
      paused: true,
    );
    addTearDown(game.dispose);
    Future<void> open(String city) async {
      game.clickOn(province: map.province(city));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ListenableBuilder(
                listenable: game,
                builder: (context, _) => CityOrders(
                  key: ValueKey(city),
                  game: game,
                  provinceId: city,
                ),
              ),
            ),
          ),
        ),
      );
    }

    await open('A'); // no station there
    expect(find.text('Railways'), findsNothing);

    await open('B');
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
          otherGauge: converting > 0,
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
    Future<void> show(Railway railway) => tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: DetailLines(
            map: map,
            state: withStation(railways: {'r4': railway}),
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
      },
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
