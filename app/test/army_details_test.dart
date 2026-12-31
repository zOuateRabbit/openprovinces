import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/clock_bar.dart' show formatStoryTime;
import 'package:openprovinces/map/army_details.dart';
import 'package:openprovinces/map/hover_card.dart';
import 'package:openprovinces/map/unit_icons.dart';

void main() {
  late GameMap map;

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  GameState start() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
  );

  /// As wide as the hover card, the narrowest place it is in.
  Future<void> show(
    WidgetTester tester,
    GameState state,
    Army army, {
    double speed = 24,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Material(
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: HoverCard.width - 20, // its padding
            child: ArmyDetails(
              map: map,
              state: state,
              army: army,
              speed: speed,
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('by train: boarding, then riding', (tester) async {
    // Westmark to Midvale, on track laid all the way.
    final start = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
      extraOwners: {'C': 'p1'},
    );
    final sent = orderMove(
      start.copyWith(
        railways: {
          'r2': Railway(working: [KmSpan(0, map.road('r2').length)]),
        },
      ),
      map,
      'p1',
      'army-1',
      'C',
    );
    final boarding = advance(sent, map, const Duration(hours: 1));
    await show(tester, boarding, boarding.armies.first);
    expect(find.text('To Midvale, boarding a train'), findsOneWidget);
    expect(find.byIcon(Icons.train), findsOneWidget);

    final riding = advance(boarding, map, const Duration(hours: 6));
    await show(tester, riding, riding.armies.first);
    expect(find.text('To Midvale, by train'), findsOneWidget);
  });

  test('formatCountdown: precise under a day', () {
    expect(formatCountdown(Duration.zero), '0:00');
    expect(formatCountdown(const Duration(milliseconds: 200)), '0:01');
    expect(formatCountdown(const Duration(seconds: 9)), '0:09');
    expect(formatCountdown(const Duration(minutes: 36, seconds: 48)), '36:48');
    expect(
      formatCountdown(const Duration(hours: 1, minutes: 2, seconds: 5)),
      '1:02:05',
    );
    expect(formatCountdown(const Duration(days: 2, hours: 4)), '2 d 4 h');
    expect(formatCountdown(const Duration(seconds: -3)), '0:00');
  });

  test('realTime: a story day is an hour at speed 24', () {
    expect(realTime(const Duration(days: 1), 24), const Duration(hours: 1));
    expect(realTime(const Duration(days: 1), 240), const Duration(minutes: 6));
  });

  testWidgets('standing: men, guns, morale, where it is', (tester) async {
    final state = start();
    final army = state.armies[0].copyWith(units: const {'infantry': 31000});
    await show(tester, state, army);
    expect(find.text('1st Army'), findsOneWidget);
    expect(find.byTooltip('Owner: Westmark'), findsOneWidget);
    expect(find.text('31,000'), findsOneWidget);
    expect(find.text('In Westmark'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is UnitIconView && w.icon == UnitIcon.gun,
      ),
      findsNothing, // no guns, had or wanted
    );
  });

  testWidgets('on its way: the real time left follows the speed', (
    tester,
  ) async {
    final state = const MarchOrder('army-1', 'E').apply(start(), map, 'p1');
    final army = state.armies[0];
    final days = plannedDaysToArrive(army, state, map);
    final story = Duration(
      microseconds: (days * Duration.microsecondsPerDay).round(),
    );
    final date = formatStoryTime(state.gameTime.add(story));

    for (final speed in [1.0, 100.0]) {
      await show(tester, state, army, speed: speed);
      expect(find.text('To Eastholm'), findsOneWidget);
      final left = formatCountdown(realTime(story, speed));
      expect(find.text('in $left · $date'), findsOneWidget);
    }
  });
}
