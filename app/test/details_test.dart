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
