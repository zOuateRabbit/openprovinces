import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game: Westmark's army (p1, army-1) in A, Eastholm's (p2,
  /// army-2) in E.
  GameState game() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
  );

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
    test('Westmark to Eastholm: 100 km at 25 km/day', () {
      final ordered = orderMove(game(), map, 'p1', 'army-1', 'E');
      expect(daysToArrive(westArmy(ordered), map), closeTo(4, 1e-9));
      final after = advance(ordered, map, const Duration(days: 1));
      expect(daysToArrive(westArmy(after), map), closeTo(3, 1e-9));
    });

    test('an army standing in a city: 0', () {
      expect(daysToArrive(westArmy(game()), map), 0);
    });
  });
}
