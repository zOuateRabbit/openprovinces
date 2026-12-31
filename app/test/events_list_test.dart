import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/events_list.dart';
import 'package:openprovinces/game/game_controller.dart';

void main() {
  late GameMap map;
  final noon = DateTime.utc(1914, 6, 2, 12);

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  GameState newState({List<GameEvent> events = const []}) => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
  ).copyWith(events: events);

  String text(GameEvent e) => eventText(newState(), map, e);

  test('eventText: a road battle is "near" its nearer city', () {
    expect(
      text(BattleStarted(noon, 'C', ['p1', 'p2'], roadId: 'r7')),
      'Battle near Midvale: Westmark vs Eastholm',
    );
    expect(
      text(BattleDay(noon, 'C', 2, {'p1': 2400}, roadId: 'r7')),
      'Near Midvale, day 2: Westmark lost 2.4k',
    );
    expect(
      text(BattleEnded(noon, 'C', 'p1', {'p2': 7000}, roadId: 'r7')),
      'Westmark won near Midvale: Eastholm lost 7k',
    );
    expect(
      text(ArmyBroke(noon, 'C', 'p2', '1st Army', 'E', roadId: 'r7')),
      "Eastholm's 1st Army broke near Midvale, retreating to Eastholm",
    );
    expect(
      text(ArmyDestroyed(noon, 'C', 'p2', '2nd Army', roadId: 'r7')),
      "Eastholm's 2nd Army was destroyed near Midvale",
    );
  });

  test('eventText: a rebellion, back to its owner or free', () {
    expect(
      text(ProvinceRebelled(noon, 'D', 'p1', 'p2')),
      'Southfen rebelled against Westmark, back to Eastholm',
    );
    expect(
      text(ProvinceRebelled(noon, 'C', 'p1', null)),
      'Midvale rebelled against Westmark and is free',
    );
    expect(
      text(
        ProvinceRebelled(noon, 'C', 'p1', null, fledMen: 1200, fledToId: 'B'),
      ),
      'Midvale rebelled against Westmark and is free; '
      '1.2k men fled to Northwood',
    );
  });

  test('eventText: a building finished or repaired', () {
    expect(
      text(BuildingFinished(noon, 'B', 'p1', Building.fortress)),
      'Westmark built a fortress in Northwood',
    );
    expect(
      text(BuildingFinished(noon, 'B', 'p1', Building.barracks)),
      'Westmark built barracks in Northwood',
    );
    expect(
      text(
        BuildingFinished(
          noon,
          'B',
          'p1',
          Building.recruitmentOffice,
          repaired: true,
        ),
      ),
      'Westmark repaired the recruitment office in Northwood',
    );
  });

  test('eventText: a railway finished, repaired or cut', () {
    expect(
      text(RailwayFinished(noon, 'B', 'p1', roadId: 'r4')),
      'Westmark finished the railway Northwood–Midvale',
    );
    expect(
      text(RailwayFinished(noon, 'B', 'p1', roadId: 'r4', repaired: true)),
      'Westmark repaired the railway Northwood–Midvale',
    );
    expect(
      text(RailwayFinished(noon, 'B', 'p1', roadId: 'r4', converted: true)),
      'Westmark converted the railway Northwood–Midvale to its gauge',
    );
    expect(
      text(RailwayCut(noon, 'C', 'p1', roadId: 'r4')),
      "Westmark's railway Northwood–Midvale was cut near Midvale",
    );
  });

  test('eventText: a nation defeated, a victory near, prevented, won', () {
    const capitals = VictoryCondition.allCapitals;
    expect(text(NationDefeated(noon, 'E', 'p2')), 'Eastholm is defeated');
    expect(
      text(
        VictoryNear(noon, 'A', 'p1', capitals, DateTime.utc(1914, 6, 3, 14)),
      ),
      'Westmark holds all capitals, and wins on 3 June 1914, 14:00 '
      'unless stopped',
    );
    expect(
      text(VictoryPrevented(noon, 'A', 'p1', capitals)),
      'Westmark no longer holds all capitals',
    );
    expect(text(MatchWon(noon, 'A', 'p1', capitals)), 'Westmark won the match');
  });

  test('eventText: one line per kind of event', () {
    expect(
      text(BattleStarted(noon, 'C', ['p1', 'p2'])),
      'Battle at Midvale: Westmark vs Eastholm',
    );
    expect(
      text(BattleDay(noon, 'C', 2, {'p1': 2400, 'p2': 3100})),
      'Midvale, day 2: Westmark lost 2.4k, Eastholm lost 3.1k',
    );
    expect(
      text(BattleEnded(noon, 'C', 'p1', {'p1': 5000, 'p2': 7000})),
      'Westmark won at Midvale: Westmark lost 5k, Eastholm lost 7k',
    );
    expect(
      text(BattleEnded(noon, 'C', null, {'p1': 50})),
      'Battle at Midvale over, nobody left: Westmark lost 50',
    );
    expect(
      text(ProvinceCaptured(noon, 'C', 'p1', null)),
      'Westmark took Midvale',
    );
    expect(
      text(ProvinceCaptured(noon, 'D', 'p1', 'p2')),
      'Westmark took Southfen from Eastholm',
    );
    expect(
      text(ArmyBroke(noon, 'C', 'p2', '1st Army', 'E')),
      "Eastholm's 1st Army broke at Midvale, retreating to Eastholm",
    );
    expect(
      text(ArmySurrendered(noon, 'C', 'p2', '2nd Army', 4200)),
      "Eastholm's 2nd Army surrendered at Midvale (4.2k men)",
    );
    expect(
      text(ArmyDestroyed(noon, 'C', 'p2', '3rd Army')),
      "Eastholm's 3rd Army was destroyed at Midvale",
    );
  });

  test('eventText: shelling a garrison, or an army', () {
    final morning = noon.subtract(const Duration(hours: 5));
    expect(
      text(ShellingStarted(noon, 'C', 'p1', '1st Army', neutralSide, null)),
      "Westmark's 1st Army shells Midvale",
    );
    expect(
      text(
        ShellingEnded(
          noon,
          'C',
          'p1',
          '1st Army',
          neutralSide,
          null,
          1200,
          morning,
        ),
      ),
      "Westmark's 1st Army stopped shelling Midvale: 1.2k men in 5h",
    );
    expect(
      text(
        ShellingStarted(
          noon,
          'C',
          'p2',
          '2nd Army',
          'p1',
          '1st Army',
          roadId: 'r7',
        ),
      ),
      "Eastholm's 2nd Army shells Westmark's 1st Army near Midvale",
    );
    expect(
      text(
        ShellingEnded(
          noon,
          'C',
          'p2',
          '2nd Army',
          'p1',
          '1st Army',
          8,
          noon.subtract(const Duration(minutes: 20)),
        ),
      ),
      "Eastholm's 2nd Army stopped shelling Westmark's 1st Army at "
      'Midvale: 8 men in under 1h',
    );
    // In the Battles kind, about both sides, coloured by who shells.
    final e = ShellingStarted(noon, 'C', 'p2', '2nd Army', 'p1', '1st Army');
    expect(kindOf(e), EventKind.battles);
    expect(playersIn(e), {'p1', 'p2'});
    expect(actorOf(e), 'p2');
  });

  test('formatShortTime', () {
    expect(formatShortTime(DateTime.utc(1914, 6, 2, 9, 5)), '2 Jun, 09:05');
  });

  testWidgets('newest first; a click selects the city, with no order', (
    tester,
  ) async {
    final game = GameController(
      map: map,
      playerId: 'p1',
      state: newState(
        events: [
          ProvinceCaptured(noon, 'C', 'p1', null),
          ProvinceCaptured(noon.add(const Duration(hours: 1)), 'D', 'p1', 'p2'),
        ],
      ),
      vsync: const TestVSync(),
    )..togglePause();
    addTearDown(game.dispose);
    // Our army selected: a plain clickOn(Southfen) would march it there.
    game.clickOn(army: game.state.armies[0]);

    await tester.pumpWidget(
      MaterialApp(
        home: Material(child: EventsList(game: game)),
      ),
    );
    final lines = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((t) => (t.title! as Text).data)
        .toList();
    expect(lines, [
      'Westmark took Southfen from Eastholm', // newest
      'Westmark took Midvale',
    ]);

    await tester.tap(find.text('Westmark took Southfen from Eastholm'));
    expect(game.selectedProvince?.id, 'D');
    expect(game.selectedArmy, isNull);
    expect(game.state.armies[0].moving, isFalse); // no march ordered
  });

  group('filter', () {
    final battle = BattleStarted(noon, 'C', ['p1', 'p2']);
    final built = BuildingFinished(noon, 'E', 'p2', Building.farm);
    final taken = ProvinceCaptured(noon, 'C', 'p1', null);

    test('kinds: battles, cities, buildings, armies', () {
      expect(kindOf(battle), EventKind.battles);
      expect(kindOf(taken), EventKind.cities);
      expect(kindOf(built), EventKind.buildings);
      expect(kindOf(ArmyDestroyed(noon, 'C', 'p2', 'x')), EventKind.armies);
    });

    test('empty lets all through; kinds and players both must match', () {
      expect(passes(noEventFilter, built), isTrue);
      const onlyBuildings = (kinds: {EventKind.buildings}, players: <String>{});
      expect(passes(onlyBuildings, built), isTrue);
      expect(passes(onlyBuildings, battle), isFalse);
      const eastholm = (kinds: <EventKind>{}, players: {'p2'});
      expect(passes(eastholm, battle), isTrue); // they fought in it
      expect(passes(eastholm, taken), isFalse); // Westmark took a free city
      const eastBuilt = (kinds: {EventKind.buildings}, players: {'p1'});
      expect(passes(eastBuilt, built), isFalse); // Eastholm's building
    });

    testWidgets('the filter menu filters the list', (tester) async {
      final game = GameController(
        map: map,
        playerId: 'p1',
        state: newState(events: [battle, built, taken]),
        vsync: const TestVSync(),
        paused: true,
      );
      addTearDown(game.dispose);
      var filter = noEventFilter;
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: StatefulBuilder(
              builder: (context, setState) => EventsList(
                game: game,
                filter: filter,
                onFilter: (f) => setState(() => filter = f),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(ListTile), findsNWidgets(3));
      expect(find.text('All events'), findsOneWidget);
      await tester.tap(find.byTooltip('Filter events')); // opens the menu
      await tester.pump();
      await tester.tap(find.widgetWithText(CheckboxMenuButton, 'Buildings'));
      await tester.pump(); // the menu acts after this frame...
      await tester.pump(); // ...and the list redraws
      expect(find.byType(ListTile), findsOneWidget);
      expect(find.text('Eastholm built a farm in Eastholm'), findsOneWidget);
      // Still open: tick a player too.
      await tester.tap(find.widgetWithText(CheckboxMenuButton, 'Westmark'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Nothing with these filters.'), findsOneWidget);
      expect(find.text('Buildings · Westmark'), findsOneWidget);
      expect(find.text('2'), findsOneWidget); // the badge
      await tester.tap(find.text('Clear filters'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(ListTile), findsNWidgets(3));
    });
  });
}
