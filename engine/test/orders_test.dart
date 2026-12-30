import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game: Westmark's army (p1, army-1) in A, Eastholm's (p2,
  /// army-2) in E. Westmark holds the rest, and every road: it marches at
  /// full speed (but near Eastholm, which takes its roads back in time).
  GameState game() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    extraOwners: const {'B': 'p1', 'C': 'p1', 'D': 'p1'},
  ).copyWith(roads: roadsHeldBy('p1', map));

  /// [state] with Westmark's army placed on a road.
  GameState onRoad(
    GameState state,
    String from,
    String roadId,
    double progress, {
    bool moving = true,
  }) => state.copyWith(
    armies: [
      state.armies[0].copyWith(
        provinceId: from,
        roadId: roadId,
        progress: progress,
        moving: moving,
      ),
      state.armies[1],
    ],
  );

  Army westArmy(GameState state) => state.armies[0];

  group('orderMove', () {
    test('from a city: the fastest path', () {
      final army = westArmy(orderMove(game(), map, 'p1', 'army-1', 'E'));
      expect(army.roadId, 'r2');
      expect(army.path, ['r7']);
      expect(army.moving, isTrue);
    });

    test('to its own city: the army stays', () {
      final army = westArmy(orderMove(game(), map, 'p1', 'army-1', 'A'));
      expect(army.roadId, isNull);
      expect(army.moving, isFalse);
    });

    test('on a road, going ahead', () {
      final state = onRoad(game(), 'A', 'r2', 0.5);
      final army = westArmy(orderMove(state, map, 'p1', 'army-1', 'E'));
      expect(army.provinceId, 'A');
      expect(army.progress, 0.5);
      expect(army.path, ['r7']);
    });

    test('on a road, turning back when that is faster', () {
      // 10 km out of Westmark on r2. To Northwood: ahead 40 + 50 = 90,
      // back 10 + 70.7 = 80.7, so it turns back.
      final state = onRoad(game(), 'A', 'r2', 0.2);
      final army = westArmy(orderMove(state, map, 'p1', 'army-1', 'B'));
      expect(army.provinceId, 'C'); // now coming from Midvale's end
      expect(army.roadId, 'r2');
      expect(army.progress, closeTo(0.8, 1e-9));
      expect(army.path, ['r1']);
      expect(army.moving, isTrue);
    });

    test('turning back home, then arriving', () {
      // 15 km out on r2, sent back to Westmark: 15 km at 25 km/day.
      final state = onRoad(game(), 'A', 'r2', 0.3);
      final ordered = orderMove(state, map, 'p1', 'army-1', 'A');
      final after = advance(ordered, map, const Duration(hours: 15)); // 0.625 d
      final army = westArmy(after);
      expect(army.provinceId, 'A');
      expect(army.roadId, isNull);
    });

    test('a stopped army on a road moves again', () {
      final state = onRoad(game(), 'A', 'r2', 0.5, moving: false);
      final army = westArmy(orderMove(state, map, 'p1', 'army-1', 'E'));
      expect(army.moving, isTrue);
      expect(army.path, ['r7']);
    });

    test("ordering someone else's army throws", () {
      expect(
        () => orderMove(game(), map, 'p2', 'army-1', 'E'),
        throwsStateError,
      );
    });

    test('no route: the state comes back unchanged', () {
      final islands = GameMap(
        id: 'islands',
        name: 'Islands',
        provinces: const [
          MapProvince(
            id: 'X',
            name: 'X',
            city: Point(0, 0),
            terrain: Terrain.plains,
            baseRecruitment: 1,
          ),
          MapProvince(
            id: 'Y',
            name: 'Y',
            city: Point(10, 0),
            terrain: Terrain.plains,
            baseRecruitment: 1,
          ),
        ],
        roads: [],
      );
      final state = newGame(
        map: islands,
        players: const [Player(id: 'p1', name: 'X', capitalId: 'X')],
        start: DateTime.utc(1914, 6, 1),
      );
      expect(orderMove(state, islands, 'p1', 'army-1', 'Y'), same(state));
    });
  });

  test('orderStop halts the army where it is', () {
    final state = onRoad(game(), 'A', 'r2', 0.5);
    final army = westArmy(orderStop(state, 'p1', 'army-1'));
    expect(army.moving, isFalse);
    expect(army.path, isEmpty);
    expect(army.roadId, 'r2');
    expect(army.progress, 0.5);
  });

  group('destinationOf', () {
    test('a marching army: the end of its last road', () {
      final ordered = orderMove(game(), map, 'p1', 'army-1', 'E');
      expect(destinationOf(westArmy(ordered), map), 'E');
    });

    test('an army in a city: that city', () {
      expect(destinationOf(westArmy(game()), map), 'A');
    });

    test('an army stopped in a city on its way: the end of its kept route', () {
      // Stopped in Midvale by a battle, still holding r7 to Eastholm.
      final halted = westArmy(game()).enterCity('C').copyWith(path: ['r7']);
      expect(destinationOf(halted, map), 'E');
    });
  });

  group('daysToArrive', () {
    test('Westmark to Eastholm: 30 km at 25 km/day', () {
      final ordered = orderMove(game(), map, 'p1', 'army-1', 'E');
      expect(daysToArrive(westArmy(ordered), ordered, map), closeTo(1.2, 1e-9));
      final after = advance(ordered, map, const Duration(hours: 12));
      // 17.5 km left, of which Eastholm has taken back 2.5 km.
      expect(
        daysToArrive(westArmy(after), after, map),
        closeTo(15 / 25 + 2.5 / 20, 1e-9),
      );
    });

    test('an army standing in a city: 0', () {
      expect(daysToArrive(westArmy(game()), game(), map), 0);
    });
  });

  group('orderMoveTo: a spot on a road', () {
    test('through Midvale, then 3 km along r7, where it stops', () {
      final ordered = orderMoveTo(game(), map, 'p1', 'army-1', 'r7', 3);
      final army = westArmy(ordered);
      expect(army.roadId, 'r2');
      expect(army.path, ['r7']);
      expect(army.stopKm, 3);
      // 15 + 3 km
      expect(daysToArrive(army, ordered, map), closeTo(18 / 25, 1e-9));
      final after = advance(ordered, map, const Duration(days: 1));
      final stopped = westArmy(after);
      expect(stopped.roadId, 'r7');
      expect(stopped.provinceId, 'C');
      expect(stopped.progress, closeTo(3 / 15, 1e-9));
      expect(stopped.moving, isFalse);
      expect(stopped.stopKm, isNull); // arrived
    });

    test('enters the road by its quicker end', () {
      // r3 runs from Westmark (A) to Southfen (D), about 21.2 km, at half
      // speed. 19.5 km from A is quicker through Midvale and Southfen
      // (30 + 2 × 1.7 km) than straight along it (2 × 19.5 km).
      final r3 = map.road('r3');
      final ordered = orderMoveTo(game(), map, 'p1', 'army-1', 'r3', 19.5);
      expect(westArmy(ordered).roadId, 'r2');
      expect(westArmy(ordered).path, ['r5', 'r3']);
      final after = advance(ordered, map, const Duration(days: 10));
      final stopped = westArmy(after);
      expect(stopped.roadId, 'r3');
      expect(stopped.provinceId, 'D'); // came in from Southfen
      expect(stopped.progress, closeTo(1 - 19.5 / r3.length, 1e-9));
    });

    test('already on the road: straight there, turning back if needed', () {
      final state = onRoad(game(), 'C', 'r7', 0.5); // 7.5 km, toward E
      final ahead = westArmy(orderMoveTo(state, map, 'p1', 'army-1', 'r7', 12));
      expect(ahead.provinceId, 'C');
      expect(ahead.path, isEmpty);
      expect(daysToArrive(ahead, state, map), closeTo(4.5 / 25, 1e-9));
      final back = westArmy(orderMoveTo(state, map, 'p1', 'army-1', 'r7', 3));
      expect(back.provinceId, 'E'); // turned back
      expect(back.path, isEmpty);
      expect(daysToArrive(back, state, map), closeTo(4.5 / 25, 1e-9));
    });

    test('halted by a battle on the way, it keeps its route and stop', () {
      // Eastholm's army waits in Midvale, on the way.
      var state = game();
      state = state.copyWith(
        armies: [state.armies[0], state.armies[1].enterCity('C')],
      );
      state = orderMoveTo(state, map, 'p1', 'army-1', 'r7', 10);
      state = advance(state, map, const Duration(hours: 16)); // there at 14h24
      final halted = westArmy(state);
      expect(halted.roadId, isNull); // fighting in Midvale
      expect(halted.path, ['r7']);
      expect(halted.stopKm, 10);
    });

    test('a move to a city drops the stop', () {
      var state = orderMoveTo(game(), map, 'p1', 'army-1', 'r7', 10);
      state = orderMove(state, map, 'p1', 'army-1', 'C');
      expect(westArmy(state).stopKm, isNull);
    });
  });

  group('orderAddStop: stops on the way', () {
    const viaB = Waypoint.city('B');

    test('to Eastholm through Northwood, not the fastest way', () {
      var state = orderMove(game(), map, 'p1', 'army-1', 'B');
      state = orderAddStop(
        state,
        map,
        'p1',
        'army-1',
        const Waypoint.city('E'),
      );
      final army = westArmy(state);
      expect(army.roadId, 'r1');
      expect(army.path, isEmpty);
      expect(army.waypoints, [const Waypoint.city('E')]);
      // 1 day = 25 km: past Northwood (21.2 km), on toward Eastholm.
      final after = westArmy(advance(state, map, const Duration(days: 1)));
      expect(after.roadId, 'r6');
      expect(after.provinceId, 'B');
      expect(after.moving, isTrue);
      expect(after.waypoints, isEmpty);
    });

    test('several stops, one after the other', () {
      var state = orderMove(game(), map, 'p1', 'army-1', 'B');
      state = orderAddStop(
        state,
        map,
        'p1',
        'army-1',
        const Waypoint.city('C'),
      );
      state = orderAddStop(
        state,
        map,
        'p1',
        'army-1',
        const Waypoint.city('D'),
      );
      expect(westArmy(state).waypoints, hasLength(2));
      // 21.2 + 15 + 15 km = 2.05 days.
      final after = westArmy(advance(state, map, const Duration(days: 8)));
      expect(after.provinceId, 'D');
      expect(after.roadId, isNull);
      expect(after.waypoints, isEmpty);
    });

    test('an army with no route: a plain move', () {
      final on = westArmy(orderAddStop(game(), map, 'p1', 'army-1', viaB));
      final plain = westArmy(orderMove(game(), map, 'p1', 'army-1', 'B'));
      expect(on.roadId, plain.roadId);
      expect(on.waypoints, isEmpty);
    });

    test('a stop partway along a road: it turns back there', () {
      // 3 km along r7, then back through Midvale to Northwood.
      var state = orderMoveTo(game(), map, 'p1', 'army-1', 'r7', 3);
      state = orderAddStop(state, map, 'p1', 'army-1', viaB);
      // 18 km to the stop: 17h17.
      final back = westArmy(advance(state, map, const Duration(hours: 18)));
      expect(back.roadId, 'r7');
      expect(back.provinceId, 'E'); // turned back: coming from Eastholm's end
      expect(back.moving, isTrue);
      final there = westArmy(advance(state, map, const Duration(days: 6)));
      expect(there.provinceId, 'B');
      expect(there.roadId, isNull);
    });

    test('the last stop can be a spot on a road', () {
      var state = orderMove(game(), map, 'p1', 'army-1', 'B');
      state = orderAddStop(
        state,
        map,
        'p1',
        'army-1',
        const Waypoint.onRoad('r6', 20),
      );
      final after = westArmy(advance(state, map, const Duration(days: 5)));
      expect(after.roadId, 'r6');
      expect(after.moving, isFalse);
      expect(after.progress, closeTo(20 / map.road('r6').length, 1e-9));
    });

    test('a new move or a stop drops the stops', () {
      var state = orderMove(game(), map, 'p1', 'army-1', 'C');
      state = orderAddStop(state, map, 'p1', 'army-1', viaB);
      expect(
        westArmy(orderMove(state, map, 'p1', 'army-1', 'D')).waypoints,
        isEmpty,
      );
      expect(westArmy(orderStop(state, 'p1', 'army-1')).waypoints, isEmpty);
    });

    test('the planned route runs through the stops', () {
      var state = orderMove(game(), map, 'p1', 'army-1', 'B');
      state = orderAddStop(
        state,
        map,
        'p1',
        'army-1',
        const Waypoint.city('E'),
      );
      final route = plannedRouteOf(westArmy(state), state, map);
      expect([for (final p in route) (p.x, p.y)], [(0, 15), (15, 0), (30, 15)]);
      expect(waypointSpot(const Waypoint.onRoad('r2', 10), map).x, 10);
      // 21.2 + 21.2 km at 25 km/day.
      expect(
        plannedDaysToArrive(westArmy(state), state, map),
        closeTo(2 * map.road('r1').length / 25, 1e-9),
      );
    });

    test('halted in a city by a battle, it goes on to its next stop after', () {
      final halted = westArmy(game())
          .enterCity('C')
          .copyWith(waypoints: [const Waypoint.city('E')]);
      final army = onToNextStop(halted, game(), map);
      expect(army.roadId, 'r7');
      expect(army.moving, isTrue);
      expect(army.waypoints, isEmpty);
    });
  });
}
