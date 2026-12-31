import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/map/details.dart';

void main() {
  late GameMap map;

  setUpAll(() {
    // Read the file directly: no Flutter asset loading needed.
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  /// Westmark (p1, A) and Eastholm (p2, E); both 1st Armies moved into
  /// Midvale, Westmark's still holding r7 to Eastholm; then 5 story hours of
  /// battle.
  GameState battleInMidvale() {
    var state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
    );
    state = state.copyWith(
      armies: [
        state.armies[0].enterCity('C').copyWith(path: ['r7']),
        state.armies[1].enterCity('C'),
      ],
    );
    state = advance(state, map, Duration.zero); // the battle starts
    return advance(state, map, const Duration(hours: 5));
  }

  test('coverNote: how much cover cuts range fire', () {
    expect(coverNote(1), '');
    expect(coverNote(1.25), 'cover −20 %');
    expect(coverNote(1.5, ', '), ', cover −33 %');
  });

  test('dugInLine: an army dug in on a road', () {
    Army dug(double d) => Army(
      id: 'x',
      name: 'x',
      ownerId: 'p1',
      units: const {'infantry': 1000},
      provinceId: 'C',
      roadId: 'r7',
      dugIn: d,
    );
    expect(dugInLine(dug(0.5)), 'Dug in: 50 %, cover −20 %');
    expect(dugInLine(dug(1)), 'Entrenched, cover −33 %');
  });

  test('formatMen: short counts of men', () {
    expect(formatMen(850), '850');
    expect(formatMen(1000), '1k');
    expect(formatMen(9600), '9.6k');
    expect(formatMen(10000), '10k');
    expect(formatMen(11500), '11.5k');
    expect(formatMen(120000), '120k');
    expect(formatMenExact(850), '850');
    expect(formatMenExact(9612), '9,612');
    expect(formatMenExact(10000), '10,000');
    expect(formatMenExact(1234567), '1,234,567');
  });

  test('formatDuration: days and hours', () {
    expect(formatDuration(const Duration(hours: 5)), '5h');
    expect(formatDuration(const Duration(hours: 38)), '1d 14h');
    expect(formatDuration(const Duration(days: 2)), '2d 0h');
  });

  testWidgets('a road says who holds it', (tester) async {
    final start = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
      extraOwners: {'B': 'p1'},
    );
    Future<void> show(GameState state, String road) => tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: DetailLines(map: map, state: state, item: map.road(road)),
        ),
      ),
    );
    await show(start, 'r1'); // Westmark to Northwood, both Westmark's
    expect(find.text('Held by Westmark'), findsOneWidget);
    await show(start, 'r2'); // to Midvale, neutral
    expect(
      find.text('Held by: Westmark 7.5 km, neutral 7.5 km'),
      findsOneWidget,
    );
    await show(start, 'r5'); // Midvale to Southfen, both neutral
    expect(find.text('Neutral'), findsOneWidget);
  });

  testWidgets('heights: of a city, and the climb of a road', (tester) async {
    Future<void> show(GameMap on, Object item) => tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: DetailLines(
            map: on,
            state: newGame(
              map: on,
              players: const [
                Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
                Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
              ],
              start: DateTime.utc(1914, 6, 1),
            ),
            item: item,
          ),
        ),
      ),
    );
    await show(map, map.province('C'));
    expect(find.text('Height: 400 m'), findsOneWidget);
    // Westmark (100 m) to Midvale (400 m), 15 km: 2 %, three quarters of
    // the speed.
    await show(map, map.road('r2'));
    expect(
      find.text(
        'To Midvale: climbs 300 m, infantry 0.8 days if all theirs, '
        '1.0 if not',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'To Westmark: no climb, infantry 0.6 days if all theirs, 0.7 if not',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Highest point'), findsNothing);
    // Northwood (250 m) to Eastholm (120 m), over the ridge.
    await show(map, map.road('r6'));
    expect(find.text('Highest point: 500 m'), findsOneWidget);
    expect(find.textContaining('To Eastholm: climbs 250 m'), findsOneWidget);
    expect(find.textContaining('To Northwood: climbs 380 m'), findsOneWidget);

    // A map without heights doesn't mention them.
    final flat = GameMap.fromJson(
      jsonDecode(File('../engine/test/data/test_map.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    await show(flat, flat.province('C'));
    expect(find.textContaining('Height'), findsNothing);
    await show(flat, flat.road('r2'));
    expect(
      find.text('Infantry: 0.6 days if all theirs, 0.7 if not'),
      findsOneWidget,
    );
  });

  test('armyStatus: in a city, fighting, fighting on its way', () {
    final state = battleInMidvale();
    expect(
      armyStatus(state, map, state.armies[0]),
      'Fighting at Midvale, then to Eastholm',
    );
    expect(armyStatus(state, map, state.armies[1]), 'Fighting at Midvale');
    final peace = state.copyWith(battles: const []);
    expect(armyStatus(peace, map, state.armies[1]), 'In Midvale');
  });

  /// Westmark marching from Midvale and Eastholm from Eastholm, head on
  /// along r7, until they meet (about a story day): nearer Eastholm, as
  /// Westmark goes downhill.
  GameState battleOnR7() {
    Army on(String id, String owner, String from) => Army(
      id: id,
      name: 'Army $id',
      ownerId: owner,
      units: const {'infantry': 10000},
      provinceId: from,
      roadId: 'r7',
      moving: true,
    );
    var state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
    ).copyWith(armies: [on('w', 'p1', 'C'), on('e', 'p2', 'E')]);
    for (var h = 0; h < 24; h++) {
      state = advance(state, map, const Duration(hours: 1));
    }
    return state;
  }

  test('armyStatus: fighting on a road, then on its way', () {
    final state = battleOnR7();
    expect(
      armyStatus(state, map, state.armies[0]),
      'Fighting on the road near Eastholm, then to Eastholm',
    );
    final cornered = state.copyWith(
      battles: [
        state.battles.single.copyWith(corneredIds: [state.armies[0].id]),
      ],
    );
    expect(
      armyStatus(cornered, map, state.armies[0]),
      'Cornered, fighting to the end on the road near Eastholm, '
      'then to Eastholm',
    );
    final stopped = state.copyWith(battles: const []);
    expect(armyStatus(stopped, map, state.armies[0]), 'Stopped on the road');
  });

  testWidgets('a road battle shows where it is and its sides', (tester) async {
    final state = battleOnR7();
    await tester.pumpWidget(
      MaterialApp(
        home: DetailLines(map: map, state: state, item: state.battles.single),
      ),
    );
    // Westmark came down from Midvale: 280 m over 15 km, 1.9 %.
    expect(find.textContaining('high ground +12 %'), findsOneWidget);
    expect(find.text('Battle near Eastholm'), findsOneWidget);
    expect(find.text('On the Midvale–Eastholm road'), findsOneWidget);
    expect(find.textContaining('Westmark: '), findsOneWidget);
    expect(find.textContaining('Eastholm: '), findsOneWidget);
  });

  test('destinationName: a city, or the road it will stop on', () {
    final army = Army(
      id: 'a',
      name: 'Test Army',
      ownerId: 'p1',
      units: const {'infantry': 10},
      provinceId: 'A',
      roadId: 'r2',
      path: const ['r7'],
      moving: true,
    );
    expect(destinationName(army, map), 'Eastholm');
    expect(
      destinationName(army.withStop(10), map),
      'the Midvale–Eastholm road',
    );
  });

  testWidgets('a group shows its total, owner and each army', (tester) async {
    final state = battleInMidvale();
    final westmark = state.armies.where((a) => a.ownerId == 'p1').toList();
    final group = [
      ...westmark,
      westmark.first.copyWith(id: 'army-9', name: '2nd Army'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: DetailLines(map: map, state: state, item: group),
        ),
      ),
    );
    expect(find.text('2 armies · ${formatMen(groupMen(group))}'), findsOne);
    expect(find.text('Owner: Westmark'), findsOneWidget);
    expect(find.textContaining('2nd Army: '), findsOneWidget);
  });

  testWidgets('a conquered city shows its morale trend and rebellion risk', (
    tester,
  ) async {
    // Westmark has taken Midvale (morale 20); Eastholm's army has gone.
    final start = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
      extraOwners: {'B': 'p1', 'D': 'p2'},
    );
    final state = start.copyWith(
      armies: [start.armies[0]],
      provinces: {
        ...start.provinces,
        'C': ProvinceState(ownerId: 'p1', morale: 20),
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: DetailLines(map: map, state: state, item: map.province('C')),
        ),
      ),
    );
    expect(find.text('Owner: Westmark (conquered)'), findsOneWidget);
    expect(find.text('Morale: 20, rising to 70'), findsOneWidget);
    expect(find.text('Rebellion risk: 10 % a day'), findsOneWidget);
  });

  testWidgets('a home city at its target: morale only, no risk', (
    tester,
  ) async {
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: DetailLines(map: map, state: state, item: map.province('A')),
        ),
      ),
    );
    expect(find.text('Owner: Westmark'), findsOneWidget);
    expect(find.text('Morale: 100'), findsOneWidget);
    expect(find.textContaining('Rebellion'), findsNothing);
    expect(find.text('Buildings: Recruitment office'), findsOneWidget);
  });

  testWidgets('buildings: damaged ones, and what is being built', (
    tester,
  ) async {
    final start = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
    );
    final state = orderBuild(
      start.copyWith(
        provinces: {
          ...start.provinces,
          'A': start.provinces['A']!.copyWith(
            buildings: {Building.recruitmentOffice, Building.fortress},
            damaged: {Building.fortress},
          ),
        },
      ),
      'p1',
      'A',
      Building.farm,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: DetailLines(map: map, state: state, item: map.province('A')),
        ),
      ),
    );
    expect(
      find.text('Buildings: Recruitment office, Fortress (damaged)'),
      findsOneWidget,
    );
    expect(find.text('Building: Farm, ready in 1d 0h'), findsOneWidget);
  });

  testWidgets('a city in battle shows how long, and each side', (tester) async {
    final state = battleInMidvale();
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: DetailLines(map: map, state: state, item: map.province('C')),
        ),
      ),
    );
    expect(find.text('Battle: 5h'), findsOneWidget);
    expect(find.textContaining('Westmark: '), findsOneWidget);
    expect(find.textContaining('Eastholm: '), findsOneWidget);
    expect(find.textContaining(', morale '), findsNWidgets(2));
  });

  testWidgets('an army short of its gun target shows both numbers', (
    tester,
  ) async {
    final state = battleInMidvale();
    final army = state.armies[0].withGunTarget(4); // it has no guns
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: DetailLines(map: map, state: state, item: army),
        ),
      ),
    );
    final guns = find.byTooltip('Guns: resupplies to 4 in its own cities');
    for (final n in ['0', '4']) {
      expect(find.descendant(of: guns, matching: find.text(n)), findsOneWidget);
    }
  });

  group('range fire', () {
    /// Westmark's 1st Army (5 guns, morale 100) shelling [target] from
    /// 6 km: Eastholm's 1st Army, or Midvale's garrison (null); 380 men
    /// killed so far.
    GameState shelling(String? target) {
      final state = newGame(
        map: map,
        players: const [
          Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
          Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
        ],
        start: DateTime.utc(1914, 6, 1),
        cityGarrison: 1000,
        startingGuns: 5,
      );
      return state.copyWith(
        barrages: [
          Barrage(
            armyId: state.armies[0].id,
            ownerId: 'p1',
            armyName: state.armies[0].name,
            targetArmyId: target,
            provinceId: target == null ? 'C' : 'E',
            targetOwnerId: target == null ? '' : 'p2',
            startedAt: state.gameTime,
            stepStartedAt: state.gameTime,
            km: 6,
            loss: 10,
            lost: 380,
          ),
        ],
      );
    }

    Future<void> show(WidgetTester tester, GameState state, Object item) =>
        tester.pumpWidget(
          MaterialApp(
            home: Material(
              child: DetailLines(map: map, state: state, item: item),
            ),
          ),
        );

    testWidgets('the firing army: what it fires at', (tester) async {
      final state = shelling(null);
      await show(tester, state, state.armies[0]);
      expect(
        find.text('Firing at: Midvale, 6.0 km, 380 killed (~250/day)'),
        findsOneWidget,
      );
    });

    testWidgets('a shelled army: who fires at it', (tester) async {
      var state = shelling(null);
      state = shelling(state.armies[1].id);
      await show(tester, state, state.armies[1]);
      expect(
        find.text(
          "Under fire: Westmark's ${state.armies[0].name}, 6.0 km, "
          '−380 so far (~250/day)',
        ),
        findsOneWidget,
      );
      await show(tester, state, state.armies[0]);
      expect(
        find.text(
          "Firing at: Eastholm's ${state.armies[1].name}, 6.0 km, "
          '380 killed (~250/day)',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a shelled city: who fires at its garrison', (tester) async {
      final state = shelling(null);
      await show(tester, state, map.province('C'));
      expect(find.textContaining("Under fire: Westmark's "), findsOneWidget);
      await show(tester, state, map.province('E'));
      expect(find.textContaining('Under fire'), findsNothing);
    });
  });
}
