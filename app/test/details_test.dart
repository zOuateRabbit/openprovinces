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
  /// along r7, until they meet halfway (about a story day).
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
      'Fighting on the road near Midvale, then to Eastholm',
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
    expect(find.text('Battle near Midvale'), findsOneWidget);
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
}
