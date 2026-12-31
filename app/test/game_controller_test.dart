import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openprovinces/game/backend.dart';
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
  Future<GameController> newController(
    WidgetTester tester, {
    int startingGuns = 0,
  }) async {
    final game = GameController(
      map: map,
      playerId: 'p1',
      state: newGame(
        map: map,
        players: const [
          Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
          Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
        ],
        start: start,
        startingGuns: startingGuns,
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

  testWidgets('at 24× (the default), a real second adds 24 story ones', (
    tester,
  ) async {
    final game = await newController(tester);
    await frames(tester, 10, const Duration(milliseconds: 100));
    expect(game.state.gameTime, start.add(const Duration(seconds: 24)));
  });

  testWidgets('at 1440×, one real second adds 24 story minutes', (
    tester,
  ) async {
    final game = (await newController(tester))..speed = 1440;
    await frames(tester, 10, const Duration(milliseconds: 100));
    expect(game.state.gameTime, start.add(const Duration(minutes: 24)));
  });

  testWidgets('time notifies the map every frame, the rest once a second', (
    tester,
  ) async {
    final game = await newController(tester);
    var frameCount = 0, slowCount = 0;
    game.frame.addListener(() => frameCount++);
    game.addListener(() => slowCount++);
    await frames(tester, 20, const Duration(milliseconds: 100)); // 2 s
    expect(frameCount, 20);
    expect(slowCount, 2);
    game.togglePause(); // an action: at once
    expect(slowCount, 3);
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

  group('clickOn', () {
    testWidgets('own army, Move to, then a city: it marches, still selected', (
      tester,
    ) async {
      final game = await newController(tester);
      game.clickOn(army: game.state.armies[0]); // Westmark's army
      expect(game.selectedArmy?.id, 'army-1');

      game.toggleChoosingMove();
      expect(game.choosingMove, isTrue);
      game.clickOn(province: map.province('E'));
      final army = game.state.armies[0];
      expect(army.roadId, 'r2');
      expect(army.moving, isTrue);
      expect(game.selectedArmy?.id, 'army-1'); // its route shows
      expect(game.selectedProvince, isNull); // not the city
      expect(game.choosingMove, isFalse); // the mode ends with the order
    });

    testWidgets('own army, then a city without Move to: the city', (
      tester,
    ) async {
      final game = await newController(tester);
      game.clickOn(army: game.state.armies[0]);
      game.clickOn(province: map.province('E'));
      expect(game.state.armies[0].moving, isFalse); // no order
      expect(game.selectedProvince?.id, 'E');
      expect(game.selectedArmy, isNull);
    });

    testWidgets('Esc ends Move to first, then clears the selection', (
      tester,
    ) async {
      final game = await newController(tester);
      game.clickOn(army: game.state.armies[0]);
      game.toggleChoosingMove();
      game.escape();
      expect(game.choosingMove, isFalse);
      expect(game.selectedArmy?.id, 'army-1');
      game.escape();
      expect(game.selectedArmy, isNull);
    });

    testWidgets('own army, Move to, then a road spot: it marches to stop', (
      tester,
    ) async {
      final game = await newController(tester);
      game.clickOn(army: game.state.armies[0]); // Westmark's army
      game.toggleChoosingMove();
      game.clickOn(road: map.road('r7'), km: 10);
      expect(game.selectedArmy?.id, 'army-1');
      final army = game.state.armies[0];
      expect(army.moving, isTrue);
      expect(army.path, ['r7']);
      expect(army.stopKm, 10);
    });

    testWidgets('a road spot with nothing selected: no order', (tester) async {
      final game = await newController(tester);
      game.clickOn(road: map.road('r7'), km: 10);
      expect(game.state.armies.any((a) => a.moving), isFalse);
    });

    testWidgets('enemy army, then a city: the city is selected, no order', (
      tester,
    ) async {
      final game = await newController(tester);
      game.clickOn(army: game.state.armies[1]); // Eastholm's army
      expect(game.selectedArmy?.id, 'army-2');

      game.clickOn(province: map.province('C'));
      expect(game.selectedProvince?.id, 'C');
      expect(game.selectedArmy, isNull);
      expect(game.state.armies[1].moving, isFalse);
    });

    testWidgets('nothing: the selection is cleared', (tester) async {
      final game = await newController(tester);
      game.clickOn(province: map.province('C'));
      game.clickOn();
      expect(game.selectedProvince, isNull);
      expect(game.selectedArmy, isNull);
    });
  });

  group('clickOnGroup', () {
    /// Westmark's 1st Army and a 2nd Army of 4k, both in Westmark.
    Future<GameController> twoInWestmark(WidgetTester tester) async {
      final game = await newController(tester);
      game.clickOn(province: map.province('A'));
      game.raiseArmyFromSelected(4000);
      return game;
    }

    testWidgets('selects the group: its armies, nothing else', (tester) async {
      final game = await twoInWestmark(tester);
      game.clickOnGroup(
        game.state.armies.where((a) => a.ownerId == 'p1').toList(),
      );
      expect([for (final a in game.selectedGroup) a.id], ['army-1', 'army-3']);
      expect(game.selectedArmy, isNull);
      expect(game.selectedProvince, isNull);
    });

    testWidgets('picking one of its armies selects it, ending the group', (
      tester,
    ) async {
      final game = await twoInWestmark(tester);
      final ours = game.state.armies.where((a) => a.ownerId == 'p1').toList();
      game.clickOnGroup(ours);
      game.clickOn(army: ours[1]);
      expect(game.selectedArmy?.id, 'army-3');
      expect(game.selectedGroup, isEmpty);
    });

    testWidgets('a group of one is just that army', (tester) async {
      final game = await newController(tester);
      game.clickOnGroup([game.state.armies[0]]);
      expect(game.selectedArmy?.id, 'army-1');
      expect(game.selectedGroup, isEmpty);
    });

    testWidgets('our group, Move to, then a city: they all march', (
      tester,
    ) async {
      final game = await twoInWestmark(tester);
      game.clickOnGroup(
        game.state.armies.where((a) => a.ownerId == 'p1').toList(),
      );
      game.toggleChoosingMove();
      game.clickOn(province: map.province('C'));
      expect(game.selectedGroup, hasLength(2)); // still selected
      for (final a in game.state.armies.where((a) => a.ownerId == 'p1')) {
        expect(a.roadId, 'r2');
        expect(a.moving, isTrue);
      }
    });

    testWidgets('our group, then a road spot: they all stop there', (
      tester,
    ) async {
      final game = await twoInWestmark(tester);
      game.clickOnGroup(
        game.state.armies.where((a) => a.ownerId == 'p1').toList(),
      );
      game.toggleChoosingMove();
      game.clickOn(road: map.road('r7'), km: 10);
      expect(
        [
          for (final a in game.state.armies)
            if (a.ownerId == 'p1') a.stopKm,
        ],
        [10, 10],
      );
    });
  });

  group('clickOnBattle', () {
    /// A road battle on r7 at 25 km, between two other players' armies.
    Battle roadBattle() => Battle(
      id: 'road:x',
      provinceId: 'C',
      roadId: 'r7',
      atKm: 7.5, // halfway along r7 (15 km)
      startedAt: start,
      nextStepAt: start,
      dayEndsAt: start.add(const Duration(days: 1)),
    );

    testWidgets('nothing of ours selected: the battle is selected', (
      tester,
    ) async {
      final game = await newController(tester);
      game.clickOnBattle(roadBattle());
      expect(game.selectedArmy, isNull);
      expect(game.selectedProvince, isNull);
      // Selected by id: gone from the state, so nothing is shown.
      expect(game.selectedBattle, isNull);
    });

    testWidgets('our army, Move to: it marches to the battle spot', (
      tester,
    ) async {
      final game = await newController(tester);
      game.clickOn(army: game.state.armies[0]);
      game.toggleChoosingMove();
      game.clickOnBattle(roadBattle());
      final army = game.state.armies[0];
      expect(army.path, ['r7']);
      expect(army.stopKm, 7.5);
    });
  });

  testWidgets('fire mode: the selected army returns fire, then at will', (
    tester,
  ) async {
    final game = await newController(tester);
    expect(game.selectedFireMode, isNull); // nothing selected
    game.clickOn(army: game.state.armies[0]);
    expect(game.selectedFireMode, FireMode.returnFire);
    game.setSelectedFireMode(FireMode.atWill);
    expect(game.state.armies[0].fireMode, FireMode.atWill);
    expect(game.selectedFireMode, FireMode.atWill);
  });

  testWidgets('bombard: pick the enemy army, then send ours that far', (
    tester,
  ) async {
    final game = await newController(tester, startingGuns: 5);
    final ours = game.state.armies.firstWhere((a) => a.ownerId == 'p1');
    final theirs = game.state.armies.firstWhere((a) => a.ownerId == 'p2');
    game.clickOn(army: ours);
    expect(game.selectedGunners.map((a) => a.id), [ours.id]);
    game.toggleChoosingBombard();
    expect(game.choosingBombard, isTrue);

    // The click picks the target: the mode ends, ours stays selected.
    game.clickOn(army: theirs);
    final target = BombardTarget(
      armyId: theirs.id,
      provinceId: theirs.provinceId,
    );
    expect(game.pendingBombard, target);
    expect(game.choosingBombard, isFalse);
    expect(game.selectedArmy?.id, ours.id);
    expect(game.bombardTargetName(target), "Eastholm's ${theirs.name}");
    expect(game.bombardDistance(target), greaterThan(6));

    // The distance given: on its way to bombard from 6 km.
    game.bombardSelected(6);
    expect(game.pendingBombard, isNull);
    final army = game.state.armies.firstWhere((a) => a.id == ours.id);
    expect(army.bombard, target);
    expect(army.moving, isTrue);
  });

  testWidgets('bombard: no distance given, no order', (tester) async {
    final game = await newController(tester, startingGuns: 5);
    final ours = game.state.armies.firstWhere((a) => a.ownerId == 'p1');
    final theirs = game.state.armies.firstWhere((a) => a.ownerId == 'p2');
    game.clickOn(army: ours);
    game.toggleChoosingBombard();
    game.clickOn(army: theirs);
    game.cancelBombard();
    expect(game.pendingBombard, isNull);
    expect(game.state.armies.firstWhere((a) => a.id == ours.id).bombard, null);
  });

  group('dropArmies', () {
    testWidgets('a group dropped: each sent there, the group selected', (
      tester,
    ) async {
      final game = await newController(tester);
      game.clickOn(province: map.province('A'));
      game.raiseArmyFromSelected(4000); // army-3, with army-1 in Westmark
      final ours = game.state.armies.where((a) => a.ownerId == 'p1').toList();
      game.dropArmies(ours, province: map.province('C'));
      expect(game.selectedGroup, hasLength(2));
      expect(game.selectedArmy, isNull);
      expect(game.state.armies.where((a) => a.moving), hasLength(2));
    });

    testWidgets("an enemy's armies: no order", (tester) async {
      final game = await newController(tester);
      game.dropArmies([game.state.armies[1]], province: map.province('C'));
      expect(game.state.armies[1].moving, isFalse);
    });
  });

  group('hover', () {
    testWidgets('an army stays hovered as it moves (by id)', (tester) async {
      final game = await newController(tester);
      game.dropArmies([game.state.armies[0]], province: map.province('E'));
      game.hover(game.state.armies[0]);
      await frames(tester, 3, const Duration(milliseconds: 100));
      final hovered = game.hovered as Army;
      expect(hovered.id, 'army-1');
      expect(hovered, same(game.state.armies[0])); // this frame's object
    });

    testWidgets('a city, then nothing', (tester) async {
      final game = await newController(tester);
      game.hover(map.province('C'));
      expect(game.hovered, map.province('C'));
      game.hover(null);
      expect(game.hovered, isNull);
    });

    testWidgets('hovering the same thing again does not notify', (
      tester,
    ) async {
      final game = await newController(tester)
        ..togglePause(); // no frames notifying either
      var notified = 0;
      game.addListener(() => notified++);
      game.hover([game.state.armies[0], game.state.armies[1]]);
      game.hover([game.state.armies[0], game.state.armies[1]]);
      expect(notified, 1);
    });

    testWidgets('a hovered army that is gone is no longer hovered', (
      tester,
    ) async {
      final game = await newController(tester);
      game.clickOn(province: map.province('A'));
      game.raiseArmyFromSelected(4000); // army-3
      final raised = game.selectedArmy!;
      game.hover(raised);
      game.leaveGarrisonFromSelected(4000); // disbands it
      expect(game.hovered, isNull);
    });
  });

  testWidgets('raising an army selects it', (tester) async {
    final game = await newController(tester);
    game.clickOn(province: map.province('A')); // Westmark: garrison 10k
    game.raiseArmyFromSelected(4000);
    expect(game.selectedArmy?.name, '2nd Army');
    expect(game.selectedArmy?.units, {'infantry': 4000});
    expect(game.selectedProvince, isNull);
  });

  group('stopSelected', () {
    testWidgets('halts our own moving army', (tester) async {
      final game = await newController(tester);
      game.clickOn(army: game.state.armies[0]);
      game.toggleChoosingMove();
      game.clickOn(province: map.province('E'));
      await frames(tester, 5, const Duration(milliseconds: 100));

      game.stopSelected(); // still selected after the order
      expect(game.selectedArmy?.moving, isFalse);
      expect(game.selectedArmy?.roadId, 'r2'); // stopped on the road
    });

    testWidgets("does nothing to the enemy's army", (tester) async {
      final game = await newController(tester);
      final before = game.state;
      game.clickOn(army: game.state.armies[1]);
      game.stopSelected();
      expect(game.state.armies[1], same(before.armies[1]));
    });
  });

  test('formatStoryTime', () {
    expect(
      formatStoryTime(DateTime.utc(1914, 6, 1, 14, 5)),
      '1 June 1914, 14:05',
    );
  });

  group('stops', () {
    testWidgets('Shift+click adds a stop; the army stays selected', (
      tester,
    ) async {
      final game = await newController(tester);
      game.clickOn(army: game.state.armies[0]);
      game.toggleChoosingMove();
      game.clickOn(province: map.province('B'));
      game.clickOn(province: map.province('E'), addStop: true);
      expect(game.state.armies[0].waypoints, [const Waypoint.city('E')]);
      expect(game.selectedArmy?.id, game.state.armies[0].id);
      // Move to again: a new route, no stops.
      game.toggleChoosingMove();
      game.clickOn(province: map.province('C'));
      expect(game.state.armies[0].waypoints, isEmpty);
      expect(game.selectedArmy?.id, game.state.armies[0].id);
    });

    testWidgets('the Add stop mode lasts while the army stays selected', (
      tester,
    ) async {
      final game = await newController(tester);
      game.clickOn(army: game.state.armies[0]);
      game.toggleChoosingMove();
      game.clickOn(province: map.province('B'));
      game.toggleAddingStop();
      expect(game.addingStop, isTrue);
      game.clickOn(province: map.province('C'));
      game.clickOn(road: map.road('r5'), km: 20);
      expect(game.state.armies[0].waypoints, [
        const Waypoint.city('C'),
        const Waypoint.onRoad('r5', 20),
      ]);
      game.clickOn(); // a click on nothing: deselects, the mode ends
      expect(game.addingStop, isFalse);
      game.clickOn(army: game.state.armies[0]);
      expect(game.addingStop, isFalse);
    });
  });

  group('with a backend that has the clock (online)', () {
    /// A controller on a match at 60× whose backend is [backend]: Eastholm
    /// is a bot.
    Future<GameController> online(
      WidgetTester tester,
      _ServerLike backend,
    ) async {
      final game = GameController(
        map: map,
        playerId: 'p1',
        state: newGame(
          map: map,
          players: const [
            Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
            Player(id: 'p2', name: 'Eastholm', capitalId: 'E', isBot: true),
          ],
          start: start,
          settings: const MatchSettings(speed: 1440),
        ),
        vsync: const TestVSync(),
        paused: true, // ignored: the backend has the clock
        backend: backend,
      );
      addTearDown(game.dispose);
      await tester.pump();
      return game;
    }

    testWidgets("the match's speed, never paused, no bots here", (
      tester,
    ) async {
      final game = await online(tester, _ServerLike());
      final first = game.state;
      expect(game.paused, isFalse);
      game
        ..togglePause()
        ..speed = 1;
      expect(game.paused, isFalse);
      expect(game.speed, 1440);
      // 7 story hours, frame by frame (two bot times passed).
      await frames(tester, 175, const Duration(milliseconds: 100));
      expect(game.state.gameTime, start.add(const Duration(hours: 7)));
      // The same frames, with and without the bots: ours is without.
      GameState run({required bool bots}) {
        var s = first;
        for (var i = 0; i < 175; i++) {
          final from = s.gameTime;
          s = advance(s, map, const Duration(milliseconds: 100) * 1440);
          if (bots && botsDue(from, s.gameTime)) s = runBots(s, map);
        }
        return s;
      }

      final withBots = gameStateToJson(run(bots: true));
      final without = gameStateToJson(run(bots: false));
      expect(withBots, isNot(without)); // the bot did something
      expect(gameStateToJson(game.state), without);
    });

    testWidgets('orders: applied here at once, and handed to the backend', (
      tester,
    ) async {
      final backend = _ServerLike();
      final game = await online(tester, backend);
      game.clickOn(army: game.state.armies[0]);
      game.stopSelected();
      game.toggleChoosingMove();
      game.clickOn(province: map.province('C'));
      expect(game.state.armies[0].moving, isTrue);
      expect(backend.given.map((o) => o.toJson()), [
        const StopOrder('army-1').toJson(),
        const MarchOrder('army-1', 'C').toJson(),
      ]);
    });

    testWidgets("the backend's newer state replaces ours; its notices", (
      tester,
    ) async {
      final backend = _ServerLike();
      final game = await online(tester, backend);
      final notes = <String>[];
      final listening = game.notices.listen(notes.add);
      addTearDown(listening.cancel);
      final newer = game.state.copyWith(
        gameTime: start.add(const Duration(days: 2)),
      );
      backend.replace!(newer);
      backend.notice!('Order refused: no');
      await tester.pump();
      expect(game.state.gameTime, newer.gameTime);
      expect(notes, ['Order refused: no']);
    });
  });
}

/// A backend like the server's: it has the clock and the bots, and records
/// what it is given.
class _ServerLike implements GameBackend {
  final given = <Order>[];
  void Function(GameState)? replace;
  void Function(String)? notice;

  @override
  bool get runsBots => false;
  @override
  bool get controlsTime => false;
  @override
  bool get canSave => false;

  @override
  void start({
    required void Function(GameState state) replace,
    required void Function(String message) notice,
  }) {
    this.replace = replace;
    this.notice = notice;
  }

  @override
  void gave(List<Order> orders) => given.addAll(orders);

  @override
  void dispose() {}
}
