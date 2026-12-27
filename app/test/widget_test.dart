import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:engine/engine.dart'
    show Building, Point, Resource, buildProblem;
import 'package:material_ui/material_ui.dart' show ListTile;
import 'package:flutter_test/flutter_test.dart';

import 'package:openprovinces/main.dart';
import 'package:openprovinces/map/army_labels.dart';
import 'package:openprovinces/map/map_layout.dart';
import 'package:openprovinces/map/map_view.dart';

void main() {
  /// Starts the app and waits until the test map is loaded and drawn.
  Future<void> startApp(WidgetTester tester) async {
    // Widget tests run on a fake clock, where real file reading never
    // finishes; runAsync lets the asset load for real.
    await tester.runAsync(() async {
      await tester.pumpWidget(const OpenProvincesApp());
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(); // draw the frame with the loaded map
  }

  testWidgets('loads the test map and shows it', (tester) async {
    await startApp(tester);

    expect(find.text('OpenProvinces'), findsOneWidget);
    expect(find.byType(MapView), findsOneWidget);
    expect(find.text('1 June 1914, 00:00'), findsOneWidget); // the clock
    // The resource bar: Westmark and Northwood make 19.8k food a day, its
    // army eats 10k; the stock starts with 3 days of production.
    expect(find.text('Food 59.4k +9.8k/day'), findsOneWidget);
  });

  testWidgets('select an army, send it, stop it', (tester) async {
    await startApp(tester);
    expect(find.textContaining('Click an army to give orders'), findsOneWidget);

    // Where things are drawn, as the map computes it.
    final view = find.byType(MapView);
    final game = tester.widget<MapView>(view).game;
    final layout = MapLayout(game.map, tester.getSize(view));
    final topLeft = tester.getTopLeft(view);

    // 1. Westmark's army, clicked on its box: selected, standing, so no
    //    Stop button. (Placed as the painter did on the first frame.)
    final box = placeLabels(
      layout,
      game.state,
      playerId: game.playerId,
    ).firstWhere((l) => l.armies.first.id == game.state.armies[0].id).box;
    await tester.tapAt(topLeft + box.center);
    await tester.pump();
    expect(find.text('Owner: Westmark'), findsOneWidget); // the details
    expect(
      find.text('Click a city or a road to send it there, or drag it.'),
      findsOneWidget,
    );
    expect(find.text('Stop'), findsNothing);

    // 2. Eastholm: it marches, and Stop appears.
    final eastholm = game.map.province('E').city;
    await tester.tapAt(topLeft + layout.toScreen(eastholm));
    await tester.pump();
    expect(find.text('Stop'), findsOneWidget);

    // 3. Stop: it halts on the road.
    await tester.tap(find.text('Stop'));
    await tester.pump();
    expect(find.text('Stop'), findsNothing);
    expect(find.text('Stopped on the road'), findsOneWidget);
  });

  testWidgets('build a recruitment office in Northwood from the panel', (
    tester,
  ) async {
    await startApp(tester);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    game.togglePause(); // no story time passes during the test
    game.clickOn(province: game.map.province('B'));
    await tester.pump();
    final money = game.state.stockOf('p1', Resource.money);

    final row = find.widgetWithText(ListTile, 'Recruitment office');
    final build = find.descendant(of: row, matching: find.text('Build'));
    await tester.ensureVisible(build);
    await tester.tap(build);
    await tester.pump();

    expect(game.state.stockOf('p1', Resource.money), money - 5000);
    expect(
      find.text('Building: Recruitment office, ready in 1d 0h'),
      findsOneWidget,
    );
    // Busy now: the other buttons are disabled.
    expect(
      buildProblem(game.state, 'p1', 'B', Building.farm),
      'Already building',
    );
  });

  group('dragging an army', () {
    /// Where Westmark's army box is drawn on the first frame, on screen.
    Future<Offset> westmarkBox(WidgetTester tester) async {
      final view = find.byType(MapView);
      final game = tester.widget<MapView>(view).game;
      final layout = MapLayout(game.map, tester.getSize(view));
      final box = placeLabels(
        layout,
        game.state,
        playerId: game.playerId,
      ).firstWhere((l) => l.armies.first.id == 'army-1').box;
      return tester.getTopLeft(view) + box.center;
    }

    testWidgets('dropped on a road: it marches to that spot', (tester) async {
      await startApp(tester);
      final view = find.byType(MapView);
      final game = tester.widget<MapView>(view).game;
      final layout = MapLayout(game.map, tester.getSize(view));
      // Halfway along r7, Midvale (50, 50) to Eastholm (100, 50).
      final target =
          tester.getTopLeft(view) + layout.toScreen(const Point(75, 50));

      final drag = await tester.startGesture(await westmarkBox(tester));
      await drag.moveTo(target - const Offset(40, 0));
      await tester.pump();
      await drag.moveTo(target);
      await tester.pump();
      await drag.up();
      await tester.pump();

      final army = game.state.armies.firstWhere((a) => a.id == 'army-1');
      expect(army.moving, isTrue);
      expect(army.path, ['r7']);
      expect(army.stopKm, closeTo(25, 1));
      expect(game.selectedArmy?.id, 'army-1'); // selected by the drop
    });

    testWidgets('a group box dropped on a city: they all march', (
      tester,
    ) async {
      await startApp(tester);
      final view = find.byType(MapView);
      final game = tester.widget<MapView>(view).game;
      final layout = MapLayout(game.map, tester.getSize(view));
      final topLeft = tester.getTopLeft(view);
      game.clickOn(province: game.map.province('A'));
      game.raiseArmyFromSelected(4000); // a 2nd army in Westmark: one box
      await tester.pump();
      final box = placeLabels(
        layout,
        game.state,
        playerId: game.playerId,
      ).firstWhere((l) => l.isGroup).box;
      final midvale = topLeft + layout.toScreen(game.map.province('C').city);

      final drag = await tester.startGesture(topLeft + box.center);
      await drag.moveTo(midvale);
      await tester.pump();
      await drag.up();
      await tester.pump();

      expect(game.state.armies.where((a) => a.moving), hasLength(2));
      expect(game.selectedGroup, hasLength(2));
    });

    testWidgets('dropped on nothing: no order', (tester) async {
      await startApp(tester);
      final game = tester.widget<MapView>(find.byType(MapView)).game;
      final topLeft = tester.getTopLeft(find.byType(MapView));

      final drag = await tester.startGesture(await westmarkBox(tester));
      await drag.moveTo(topLeft + const Offset(4, 4)); // an empty corner
      await tester.pump();
      await drag.up();
      await tester.pump();

      expect(game.state.armies.any((a) => a.moving), isFalse);
    });
  });

  testWidgets('hovering shows in the panel over the selection, then leaves', (
    tester,
  ) async {
    await startApp(tester);

    // The same layout the map uses, to know where cities are drawn.
    final view = find.byType(MapView);
    final game = tester.widget<MapView>(view).game;
    final map = game.map;
    final layout = MapLayout(map, tester.getSize(view));
    final topLeft = tester.getTopLeft(view);

    // Westmark selected: its details in the panel.
    game.clickOn(province: map.province('A'));
    await tester.pump();
    expect(find.text('Westmark (capital)'), findsOneWidget);

    // A mouse, not a finger: only a mouse hovers. Over Midvale: its
    // details take the selection's place.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: topLeft + const Offset(2, 2));
    await mouse.moveTo(topLeft + layout.toScreen(map.province('C').city));
    await tester.pump();
    expect(find.text('HOVER'), findsOneWidget);
    expect(find.text('Recruits: 0/day (base 400)'), findsOneWidget);
    expect(find.text('Westmark (capital)'), findsNothing); // hidden

    // Away from everything: the selection is back.
    await mouse.moveTo(topLeft + const Offset(2, 2)); // an empty corner
    await tester.pump();
    expect(find.text('HOVER'), findsNothing);
    expect(find.text('Recruits: 0/day (base 400)'), findsNothing);
    expect(find.text('Westmark (capital)'), findsOneWidget);
  });
}
