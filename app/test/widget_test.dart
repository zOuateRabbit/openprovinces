import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:engine/engine.dart'
    show Building, FireMode, Point, Resource, troopCount;
import 'package:material_ui/material_ui.dart'
    show
        BackButton,
        Brightness,
        Card,
        CustomPaint,
        FilledButton,
        InteractiveViewer,
        ListTile,
        Matrix4,
        Scaffold,
        Theme,
        ThemeMode;
import 'package:flutter_test/flutter_test.dart';

import 'package:openprovinces/app_bar_buttons.dart';
import 'package:openprovinces/main.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey, rootBundle;
import 'package:openprovinces/game/game_controller.dart';
import 'package:openprovinces/game/local_games.dart';
import 'package:openprovinces/game/side_panel.dart';
import 'package:openprovinces/home/home_screen.dart';
import 'package:openprovinces/settings.dart'
    show bombardKm, panelOpen, themeMode, unitSymbols;
import 'package:openprovinces/map/army_labels.dart';
import 'package:openprovinces/map/details.dart' show formatMen;
import 'package:openprovinces/map/hover_card.dart';
import 'package:openprovinces/map/map_layout.dart';
import 'package:openprovinces/map/map_painter.dart';
import 'package:openprovinces/map/map_view.dart';
import 'package:openprovinces/map/unit_symbols.dart';

void main() {
  // An asset read in one test would wait for that test's clock in the next.
  setUp(rootBundle.clear);

  /// Starts the app, then a new game from the home screen, and waits until
  /// its map is loaded and drawn.
  Future<void> startApp(WidgetTester tester) async {
    await tester.pumpWidget(
      OpenProvincesApp(
        home: HomeScreen(
          openGames: () async => MemoryGames(), // never the real saves
          openAccount: () => null,
        ),
      ),
    );
    await tester.pump();
    // Widget tests run on a fake clock, where real file reading never
    // finishes; runAsync lets the assets load for real.
    for (final button in ['New game', 'Start']) {
      await tester.tap(find.text(button));
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 1)); // the next page is there
    }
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

  testWidgets('select an army, Move to, send it, stop it', (tester) async {
    await startApp(tester);
    expect(find.text('Selected'), findsNothing); // no tab: nothing selected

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
    expect(find.byTooltip('Owner: Westmark'), findsOneWidget); // the details
    expect(
      find.text(
        'Move to (M), then click a city or a road; or drag it. '
        'Shift+click adds a stop.',
      ),
      findsOneWidget,
    );
    expect(find.text('Stop (S)'), findsNothing);

    // 2. Move to: the banner says what to do; Eastholm: it marches, still
    //    selected, and Stop appears.
    await tester.tap(find.text('Move to (M)'));
    await tester.pump();
    expect(
      find.text('Click where 1st Army should go · Esc to cancel'),
      findsOneWidget,
    );
    final eastholm = game.map.province('E').city;
    await tester.tapAt(topLeft + layout.toScreen(eastholm));
    await tester.pump();
    expect(game.state.armies[0].moving, isTrue);
    expect(find.byTooltip('Owner: Westmark'), findsOneWidget); // still selected
    expect(find.textContaining('Click where'), findsNothing); // mode over
    expect(find.text('Stop (S)'), findsOneWidget);

    // 3. Stop: it halts on the road.
    await tester.tap(find.text('Stop (S)'));
    await tester.pump();
    expect(find.text('Stop (S)'), findsNothing);
    expect(find.text('Stopped on the road'), findsOneWidget);
  });

  testWidgets('Move to: hovering a city previews the route there', (
    tester,
  ) async {
    await startApp(tester);
    final view = find.byType(MapView);
    final game = tester.widget<MapView>(view).game;
    final layout = MapLayout(game.map, tester.getSize(view));
    final topLeft = tester.getTopLeft(view);
    MapPainter painter() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((c) => c.painter)
        .whereType<MapPainter>()
        .single;

    game.clickOn(army: game.state.armies[0]);
    game.setSelectedFireMode(FireMode.atWill);
    game.toggleChoosingMove();
    await tester.pump();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: topLeft + const Offset(5, 5));
    await mouse.moveTo(topLeft + layout.toScreen(game.map.province('E').city));
    await tester.pump();
    final preview = painter().drag!;
    expect(preview.armies.single.id, 'army-1');
    expect(preview.note, startsWith('To Eastholm'));
    // Its 50 guns there: Eastholm's garrison (before its army: ties go to
    // the larger, then by id), 50 × 100 men a day at 0 km, ÷ 1.25 for the
    // plains city's cover.
    expect(
      preview.note,
      endsWith('\nGuns: Eastholm 10k at 0.0 km, ~4k/day, cover −20 %'),
    );
    expect(game.state.armies[0].moving, isFalse); // only a preview

    // Returning fire (the default), it fires only if fired on.
    game.setSelectedFireMode(FireMode.returnFire);
    await mouse.moveTo(topLeft + layout.toScreen(game.map.province('C').city));
    await tester.pump();
    expect(
      painter().drag!.note,
      endsWith('~3.3k/day if fired on, cover −33 %'),
    );
    game.setSelectedFireMode(FireMode.hold);
    await mouse.moveTo(topLeft + layout.toScreen(game.map.province('E').city));
    await tester.pump();
    expect(painter().drag!.note, endsWith('\nGuns: holding fire'));
  });

  testWidgets('build a recruitment office in Northwood from the panel', (
    tester,
  ) async {
    await startApp(tester);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    game.clickOn(province: game.map.province('B')); // paused: no time passes
    await tester.pump();
    final money = game.state.stockOf('p1', Resource.money);

    // Its icon (hover: its name), then Build.
    final office = find.byTooltip('Recruitment office');
    await tester.ensureVisible(office);
    await tester.tap(office);
    await tester.pump();
    expect(find.text('Recruitment office: not built'), findsOneWidget);
    await tester.ensureVisible(find.text('Build'));
    await tester.tap(find.text('Build'));
    await tester.pump();

    expect(game.state.stockOf('p1', Resource.money), money - 5000);
    expect(
      find.text('Building: Recruitment office, ready in 1d 0h'),
      findsOneWidget,
    );
    expect(find.text('0 %, 1d 0h left'), findsOneWidget); // its progress

    // Busy now: a farm is queued, not paid yet.
    final farm = find.byTooltip('Farm');
    await tester.ensureVisible(farm);
    await tester.tap(farm);
    await tester.pump();
    await tester.ensureVisible(find.text('Queue: build'));
    await tester.tap(find.text('Queue: build'));
    await tester.pump();
    expect(game.state.provinces['B']!.queue, [Building.farm]);
    expect(game.state.stockOf('p1', Resource.money), money - 5000);
    expect(find.text('1. Farm'), findsOneWidget); // in the queue list

    // Its level 2 can be queued already; without level 1, it goes too.
    await tester.ensureVisible(find.text('Queue: build level 2'));
    await tester.tap(find.text('Queue: build level 2'));
    await tester.pump();
    expect(find.text('2. Farm 2'), findsOneWidget);
    expect(find.text('Queue: build level 3'), findsOneWidget);
    final cancel = find.byTooltip('Cancel, with its higher levels');
    await tester.ensureVisible(cancel);
    await tester.tap(cancel);
    await tester.pump();
    expect(game.state.provinces['B']!.queue, isEmpty);
  });

  testWidgets('a double-click on a building icon builds it, or queues it', (
    tester,
  ) async {
    await startApp(tester);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    game.clickOn(province: game.map.province('B'));
    await tester.pump();
    Future<void> doubleClick(String name) async {
      final icon = find.byTooltip(name);
      await tester.ensureVisible(icon);
      await tester.tap(icon);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(icon);
      await tester.pump();
    }

    await doubleClick('Recruitment office');
    expect(
      game.state.provinces['B']!.construction?.building,
      Building.recruitmentOffice,
    );
    await doubleClick('Farm'); // busy: queued
    expect(game.state.provinces['B']!.queue, [Building.farm]);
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
      // Halfway along r7, Midvale (15, 15) to Eastholm (30, 15).
      final target =
          tester.getTopLeft(view) + layout.toScreen(const Point(22.5, 15));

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
      expect(army.stopKm, closeTo(7.5, 0.3));
      expect(game.selectedArmy?.id, 'army-1'); // selected: its route shows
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
      expect(game.selectedGroup, hasLength(2)); // selected: routes show
    });

    testWidgets('dropped on nothing: no order', (tester) async {
      await startApp(tester);
      final game = tester.widget<MapView>(find.byType(MapView)).game;
      final topLeft = tester.getTopLeft(find.byType(MapView));

      final drag = await tester.startGesture(await westmarkBox(tester));
      await drag.moveTo(topLeft + const Offset(4, 4)); // an empty corner
      await tester.pump();
      // Its guns' range still goes with the pointer.
      final preview = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((c) => c.painter)
          .whereType<MapPainter>()
          .single
          .drag!;
      expect(preview.armies, isEmpty);
      expect(preview.gunners.single.id, 'army-1');
      expect(preview.pointer, const Offset(4, 4));
      await drag.up();
      await tester.pump();

      expect(game.state.armies.any((a) => a.moving), isFalse);
    });
  });

  group('circling armies', () {
    /// Starts the app with our armies in Westmark and Northwood, and gives
    /// the game and a loop around both (on screen).
    Future<(GameController, List<Offset>)> start(WidgetTester tester) async {
      await startApp(tester);
      final view = find.byType(MapView);
      final game = tester.widget<MapView>(view).game;
      final layout = MapLayout(game.map, tester.getSize(view));
      // The 1st Army marches to Northwood, in under a story day.
      final first = game.state.armies.firstWhere((a) => a.id == 'army-1');
      game.dropArmies([first], province: game.map.province('B'));
      game.speed = 24000; // a story day in about 3.6 s
      game.togglePause();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      game.togglePause();
      game.clickOn(province: game.map.province('A'));
      game.raiseArmyFromSelected(4000);
      game.clickOn(); // nothing selected
      await tester.pump();
      final boxes = [
        for (final l in placeLabels(
          layout,
          game.state,
          playerId: game.playerId,
        ))
          if (l.ownerId == game.playerId) l.box,
      ];
      expect(boxes, hasLength(2));
      final around = boxes[0].expandToInclude(boxes[1]).inflate(6);
      final topLeft = tester.getTopLeft(view);
      return (
        game,
        [
          for (final p in [
            around.topLeft,
            around.topRight,
            around.bottomRight,
            around.bottomLeft,
          ])
            topLeft + p,
        ],
      );
    }

    Future<void> draw(WidgetTester tester, List<Offset> loop) async {
      final drag = await tester.startGesture(loop.first);
      for (final p in loop.skip(1)) {
        await drag.moveTo(p);
        await tester.pump();
      }
      await drag.up();
      await tester.pump();
    }

    testWidgets('Shift+drag around two armies selects them', (tester) async {
      final (game, loop) = await start(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await draw(tester, loop);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(game.selectedGroup, hasLength(2));
    });

    testWidgets('the button, then a drag; the next drag moves the map', (
      tester,
    ) async {
      final (game, loop) = await start(tester);
      final button = find.byTooltip(
        'Select several: draw around them (Shift+drag)',
      );
      await tester.tap(button);
      await tester.pump();
      expect(game.circling, isTrue);
      await draw(tester, loop);
      expect(game.circling, isFalse);
      expect(game.selectedGroup, hasLength(2));
      game.clickOn();
      await tester.pump();
      await draw(tester, loop);
      expect(game.selectedGroup, isEmpty);
    });

    testWidgets('around nothing: the selection stays; Esc ends the mode', (
      tester,
    ) async {
      final (game, _) = await start(tester);
      game.clickOn(army: game.state.armies.first);
      game.toggleCircling();
      await tester.pump();
      final corner =
          tester.getTopLeft(find.byType(MapView)) + const Offset(2, 2);
      await draw(tester, [
        corner,
        corner + const Offset(30, 0), // more than a finger's shake
        corner + const Offset(0, 30),
      ]);
      expect(game.selectedArmy, isNotNull);
      game.toggleCircling();
      game.escape();
      expect(game.circling, isFalse);
      expect(game.selectedArmy, isNotNull); // Esc only ended the mode
    });
  });

  testWidgets('hovering shows a card by the pointer, then leaves', (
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
    // details in a card next to the pointer; the panel keeps Westmark.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: topLeft + const Offset(2, 2));
    final midvale = topLeft + layout.toScreen(map.province('C').city);
    await mouse.moveTo(midvale);
    await tester.pump();
    final recruits = find.descendant(
      of: find.byType(HoverCard),
      matching: find.text('Recruits: 0/day (base 400)'),
    );
    expect(recruits, findsOneWidget);
    final card = tester.getRect(find.byType(Card).last);
    expect(card.topLeft, midvale + const Offset(16, 16)); // below right
    expect(find.text('Westmark (capital)'), findsOneWidget); // the panel

    // Away from everything: no card.
    await mouse.moveTo(topLeft + const Offset(2, 2)); // an empty corner
    await tester.pump();
    expect(recruits, findsNothing);
    expect(find.text('Westmark (capital)'), findsOneWidget);
  });

  testWidgets('the whole-map button glides back from a zoom', (tester) async {
    await startApp(tester);
    final viewer = tester.widget<InteractiveViewer>(
      find.byType(InteractiveViewer),
    );
    final transform = viewer.transformationController!;
    transform.value = Matrix4.diagonal3Values(3, 3, 1); // zoomed in ×3

    await tester.tap(find.byTooltip('Whole map (Home)'));
    await tester.pump(); // the glide's first frame: its time 0
    await tester.pump(const Duration(milliseconds: 200)); // halfway
    final halfway = transform.value.getMaxScaleOnAxis();
    expect(halfway, inExclusiveRange(1, 3)); // gliding, not jumping
    await tester.pump(const Duration(milliseconds: 250)); // past the end
    expect(transform.value, Matrix4.identity());
  });

  /// The map's zoom now (1 = the whole map).
  double zoomOf(WidgetTester tester) => tester
      .widget<InteractiveViewer>(find.byType(InteractiveViewer))
      .transformationController!
      .value
      .getMaxScaleOnAxis();

  testWidgets('a double-click zooms in ×2', (tester) async {
    await startApp(tester);
    final corner = tester.getTopLeft(find.byType(MapView)) + const Offset(4, 4);
    await tester.tapAt(corner);
    await tester.tapAt(corner);
    await tester.pump(); // the glide's first frame
    await tester.pump(const Duration(milliseconds: 450));
    expect(zoomOf(tester), closeTo(2, 1e-9));
  });

  testWidgets('a click in the army list glides the map to it', (tester) async {
    await startApp(tester);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    final army = game.state.armies[0];
    await tester.tap(find.text('Armies (1)')); // the tab
    await tester.pump(); // the slide's first frame
    await tester.pump(const Duration(milliseconds: 500)); // it slides in
    await tester.tap(find.widgetWithText(ListTile, army.name));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(zoomOf(tester), closeTo(3, 1e-9)); // from the whole map: ×3
    expect(game.selectedArmy?.id, army.id);
    // Selected: the panel is back on its first tab, with the details.
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('SELECTED'), findsOneWidget);
  });

  testWidgets('a finished building shows a toast, which then leaves', (
    tester,
  ) async {
    await startApp(tester);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    game.clickOn(province: game.map.province('B'));
    game.buildInSelected(Building.recruitmentOffice); // ready in 1 day
    game.speed = 24000; // a story day in about 3.6 s
    game.togglePause(); // play: it starts paused
    final toast = find.text('Westmark built a recruitment office in Northwood');
    for (var i = 0; i < 50 && toast.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(toast, findsOneWidget);
    game.togglePause();
    await tester.pump(const Duration(seconds: 6)); // shown for 5 s
    await tester.pump(const Duration(seconds: 1)); // the fade
    expect(toast, findsNothing);
  });

  testWidgets('the theme picked in the settings shows in the game', (
    tester,
  ) async {
    addTearDown(() => themeMode.value = ThemeMode.system); // a global
    await startApp(tester);
    Brightness brightness() =>
        Theme.of(tester.element(find.byType(MapView))).brightness;

    for (final (name, expected) in [
      ('Dark', Brightness.dark),
      ('Light', Brightness.light),
    ]) {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1)); // the page comes in
      await tester.tap(find.text(name));
      await tester.pump();
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1)); // and leaves
      expect(brightness(), expected);
    }
  });

  testWidgets('the theme button goes light, dark, then as the system', (
    tester,
  ) async {
    addTearDown(() => themeMode.value = ThemeMode.system); // a global
    await tester.pumpWidget(
      const OpenProvincesApp(home: Scaffold(body: ThemeButton())),
    );
    for (final now in ['as the system', 'light', 'dark', 'as the system']) {
      expect(find.byTooltip('Theme: $now'), findsOneWidget);
      await tester.tap(find.byType(ThemeButton));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1)); // the theme's fade
    }
  });

  testWidgets('the unit symbols setting shows on the map', (tester) async {
    addTearDown(() => unitSymbols.value = UnitSymbolStyle.military); // global
    await startApp(tester);
    unitSymbols.value = UnitSymbolStyle.icons;
    await tester.pump();
    final painter = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<MapPainter>()
        .single;
    expect(painter.symbols, UnitSymbolStyle.icons);
  });
  testWidgets('the mouse wheel zooms smoothly, around the pointer', (
    tester,
  ) async {
    await startApp(tester);
    final view = find.byType(MapView);
    final center = tester.getCenter(view);
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(center));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -100)));
    await tester.pump(); // the glide's first frame
    await tester.pump(const Duration(milliseconds: 60));
    expect(zoomOf(tester), inExclusiveRange(1, 1.6)); // on its way
    await tester.pump(const Duration(milliseconds: 150));
    expect(zoomOf(tester), closeTo(1.6487, 1e-4)); // e^(100/200)
    // Back out: never below the whole map.
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 500)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(zoomOf(tester), closeTo(1, 1e-9));
  });

  testWidgets('the panel hides for the whole map, and comes back (P)', (
    tester,
  ) async {
    await startApp(tester);
    final screen = tester.getSize(find.byType(Scaffold)).width;
    expect(tester.getSize(find.byType(MapView)).width, lessThan(screen));

    addTearDown(() => panelOpen.value = true); // a global
    await tester.tap(find.byTooltip('Hide the panel (P)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300)); // the slide
    expect(tester.getSize(find.byType(MapView)).width, screen);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.getSize(find.byType(MapView)).width,
      screen - SidePanel.width,
    );
    expect(panelOpen.value, isTrue); // what is saved between runs
  });

  testWidgets('the Selected tab shows only while something is selected', (
    tester,
  ) async {
    await startApp(tester);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    expect(find.text('Selected'), findsNothing);
    expect(find.text('Armies (1)'), findsOneWidget);

    game.clickOn(province: game.map.province('A'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Selected'), findsOneWidget);
    expect(find.text('Westmark (capital)'), findsOneWidget); // opened

    game.clickOn(); // nothing
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Selected'), findsNothing);
    expect(find.text('YOUR ARMIES'), findsNothing); // still the panel's tabs
    expect(find.text('1st Army'), findsOneWidget); // on the Armies tab
  });

  testWidgets('the troop target: on at the army size, +, then off', (
    tester,
  ) async {
    await startApp(tester);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    final army = game.state.armies.firstWhere((a) => a.ownerId == 'p1');
    final size = troopCount(army.units);
    game.clickOn(army: army);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Refill from garrisons'), findsOneWidget);
    expect(find.text('Up to ${formatMen(size)} men'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('More'));
    await tester.tap(find.byTooltip('More'));
    await tester.pump();
    expect(game.selectedArmy!.targetMen, size + 1000);

    await tester.ensureVisible(find.text('Refill from garrisons'));
    await tester.tap(find.text('Refill from garrisons'));
    await tester.pump();
    expect(game.selectedArmy!.targetMen, isNull);
    expect(find.byTooltip('More'), findsNothing);
  });

  testWidgets('the gun target: on at its guns, + and −, then off', (
    tester,
  ) async {
    await startApp(tester);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    final army = game.state.armies.firstWhere((a) => a.ownerId == 'p1');
    final guns = army.guns; // the test game starts with guns, and that target
    game.clickOn(army: army);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Resupply guns in its cities'), findsOneWidget);
    expect(find.text('Keep $guns guns'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('More guns'));
    await tester.tap(find.byTooltip('More guns'));
    await tester.pump();
    expect(game.selectedArmy!.targetGuns, guns + 1);
    expect(
      find.text('Short of 1: it takes them in its own cities.'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Fewer guns'));
    await tester.pump();
    await tester.tap(find.byTooltip('Fewer guns'));
    await tester.pump();
    expect(game.selectedArmy!.targetGuns, guns - 1);
    expect(
      find.text('1 above: it leaves them in its next own city.'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('Resupply guns in its cities'));
    await tester.tap(find.text('Resupply guns in its cities'));
    await tester.pump();
    expect(game.selectedArmy!.targetGuns, isNull);
    expect(find.byTooltip('More guns'), findsNothing);
  });

  testWidgets('fire modes: the switch in the army panel sets them', (
    tester,
  ) async {
    await startApp(tester);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    final army = game.state.armies.firstWhere((a) => a.ownerId == 'p1');
    expect(army.guns, greaterThan(0)); // the test game starts with guns
    game.clickOn(army: army);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.text('Guns fire (range 12 km, more from higher ground):'),
      findsOneWidget,
    );

    await tester.ensureVisible(
      find.byTooltip('At will: at any enemy within range'),
    );
    await tester.tap(find.byTooltip('At will: at any enemy within range'));
    await tester.pump();
    expect(game.selectedArmy!.fireMode, FireMode.atWill);
    await tester.tap(find.byTooltip('Hold fire: never'));
    await tester.pump();
    expect(game.selectedArmy!.fireMode, FireMode.hold);
  });

  testWidgets('bombard: the button, a click on the enemy, the distance', (
    tester,
  ) async {
    await startApp(tester);
    addTearDown(() => bombardKm.value = 6); // a global
    bombardKm.value = 4; // the last distance chosen
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    final ours = game.state.armies.firstWhere((a) => a.ownerId == 'p1');
    final theirs = game.state.armies.firstWhere((a) => a.ownerId == 'p2');
    game.clickOn(army: ours);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.ensureVisible(find.text('Bombard'));
    await tester.tap(find.text('Bombard'));
    await tester.pump();
    expect(game.choosingBombard, isTrue);
    expect(find.textContaining('should bombard · Esc'), findsOneWidget);
    expect(find.text('Cancel bombard'), findsOneWidget);

    // The enemy clicked: the popup, at the last distance chosen.
    game.clickOn(army: theirs);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text("Bombard Eastholm's ${theirs.name}"), findsOneWidget);
    // 75 m above Eastholm there: a range of 12.7 km, not 12 (67 %).
    expect(find.textContaining('4.0 km · 69 % damage · ~'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Bombard'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final army = game.state.armies.firstWhere((a) => a.id == ours.id);
    expect(army.bombard?.armyId, theirs.id);
    expect(bombardKm.value, 4);
    expect(find.text("Bombarding Eastholm's ${theirs.name}"), findsOneWidget);
  });

  testWidgets('forced march: the button and F turn it on and off', (
    tester,
  ) async {
    await startApp(tester);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    final army = game.state.armies.firstWhere((a) => a.ownerId == 'p1');
    game.clickOn(army: army);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.ensureVisible(find.text('Forced march (F)'));
    await tester.tap(find.text('Forced march (F)'));
    await tester.pump();
    expect(game.selectedArmy!.forcedMarch, isTrue);
    expect(find.text('Forced march: on (F)'), findsOneWidget);
    expect(find.textContaining('forced march'), findsOneWidget); // details

    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pump();
    expect(game.selectedArmy!.forcedMarch, isFalse);
    expect(find.text('Forced march (F)'), findsOneWidget);
  });

  testWidgets('starts paused; keys: Space plays, 3 sets 240×, Escape clears', (
    tester,
  ) async {
    await startApp(tester);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    expect(game.paused, isTrue);
    game.clickOn(province: game.map.province('A'));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(game.paused, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    expect(game.speed, 240);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(game.selectedProvince, isNull);
  });
}
