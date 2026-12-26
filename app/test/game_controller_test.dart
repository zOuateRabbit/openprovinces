import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openprovinces/game/clock_bar.dart';
import 'package:openprovinces/game/game_controller.dart';

void main() {
  late GameMap map;
  final start = DateTime.utc(1914, 6, 1);

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  /// A controller on a new test game. TestVSync gives it a ticker driven
  /// by tester.pump(), so each pump is one frame. One first frame starts the
  /// ticker's count (it reports 0 elapsed), so later frames carry time.
  Future<GameController> newController(WidgetTester tester) async {
    final game = GameController(
      map: map,
      state: newGame(
        map: map,
        players: const [Player(id: 'p1', name: 'Westmark', capitalId: 'A')],
        start: start,
      ),
      vsync: const TestVSync(),
    );
    addTearDown(game.dispose); // runs even when the test fails
    await tester.pump();
    return game;
  }

  /// [count] frames, [frame] apart.
  Future<void> frames(WidgetTester tester, int count, Duration frame) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(frame);
    }
  }

  testWidgets('at 1×, one real second adds 24 story seconds', (tester) async {
    final game = await newController(tester);
    await frames(tester, 10, const Duration(milliseconds: 100));
    expect(game.state.gameTime, start.add(const Duration(seconds: 24)));
  });

  testWidgets('at 60×, one real second adds 24 story minutes', (tester) async {
    final game = (await newController(tester))..speed = 60;
    await frames(tester, 10, const Duration(milliseconds: 100));
    expect(game.state.gameTime, start.add(const Duration(minutes: 24)));
  });

  testWidgets('paused, the clock does not move', (tester) async {
    final game = (await newController(tester))..togglePause();
    await frames(tester, 10, const Duration(milliseconds: 100));
    expect(game.state.gameTime, start);
  });

  testWidgets('a long gap between frames counts as 250 ms', (tester) async {
    final game = await newController(tester);
    await tester.pump(const Duration(seconds: 2));
    // 250 ms real × 24 = 6 story seconds, not 48.
    expect(game.state.gameTime, start.add(const Duration(seconds: 6)));
  });

  test('formatStoryTime', () {
    expect(
      formatStoryTime(DateTime.utc(1914, 6, 1, 14, 5)),
      '1 June 1914, 14:05',
    );
  });
}
