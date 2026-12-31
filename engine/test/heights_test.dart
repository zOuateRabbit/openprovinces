import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  /// `up`: from Low (0 m) to High (400 m), 10 km at 4 %. `ridge`: from Low
  /// to Far (0 m), 10 km over 100 m halfway: 2 % up, then 2 % down.
  final map = GameMap.fromJson({
    'id': 'slopes',
    'name': 'Slopes',
    'provinces': [
      for (final (id, city, height) in [
        ('L', [0, 0], 0),
        ('H', [10, 0], 400),
        ('F', [0, 10], null),
      ])
        {
          'id': id,
          'name': id,
          'city': city,
          'height': ?height,
          'terrain': 'plains',
          'baseRecruitment': 100,
          'isCapital': id == 'L',
        },
    ],
    'roads': [
      {
        'id': 'up',
        'from': 'L',
        'to': 'H',
        'points': [
          [0, 0],
          [2.5, 0],
          [10, 0],
        ],
      },
      {
        'id': 'ridge',
        'from': 'L',
        'to': 'F',
        'points': [
          [0, 0],
          [0, 5, 100],
          [0, 10],
        ],
      },
    ],
  });
  final up = map.road('up');
  final ridge = map.road('ridge');

  /// Westmark (p1) holding the whole map, its army in [from], with
  /// [railways].
  GameState game(String from, {Map<String, Railway> railways = const {}}) {
    final state = newGame(
      map: map,
      players: const [Player(id: 'p1', name: 'Westmark', capitalId: 'L')],
      start: DateTime.utc(1914, 6, 1),
      extraOwners: {'H': 'p1', 'F': 'p1'},
    );
    return state.copyWith(
      roads: roadsHeldBy('p1', map),
      railways: railways,
      armies: [
        Army(
          id: 'a1',
          name: '1st Army',
          ownerId: 'p1',
          units: const {'infantry': 1000},
          provinceId: from,
        ),
      ],
    );
  }

  /// The days from [from] to [to], once sent there.
  double daysTo(
    String from,
    String to, {
    Map<String, Railway> railways = const {},
  }) {
    final sent = orderMove(game(from, railways: railways), map, 'p1', 'a1', to);
    return daysToArrive(sent.armies.single, sent, map);
  }

  group('the map', () {
    test('road ends are as high as their cities, the rest climbs evenly', () {
      expect(up.heights, [0, 100, 400]);
      expect(ridge.heights, [0, 100, 0]);
      expect(map.hasHeights, isTrue);
    });

    test('without heights, it is flat', () {
      final flat = loadTestMap();
      expect(flat.hasHeights, isFalse);
      expect(
        flat.roads.expand((r) => r.slopes).every((s) => s.slope == 0),
        isTrue,
      );
    });

    test('one height per point, or none', () {
      Road road(List<double?> heights) => Road(
        id: 'x',
        provinceA: 'L',
        provinceB: 'H',
        points: const [Point(0, 0), Point(1, 0)],
        heights: heights,
      );
      expect(road(const []).heights, [0, 0]);
      expect(road(const [null, 50]).heights, [50, 50]);
      expect(() => road(const [1]), throwsArgumentError);
    });

    test('slopes, seen each way', () {
      expect(slopeAt(up, 5, towardB: true), closeTo(4, 1e-9));
      expect(slopeAt(up, 5, towardB: false), closeTo(-4, 1e-9));
      expect(slopeAt(ridge, 2, towardB: true), closeTo(2, 1e-9));
      expect(slopeAt(ridge, 8, towardB: true), closeTo(-2, 1e-9));
      expect(metresClimbed(up, from: 'L'), closeTo(400, 1e-9));
      expect(metresClimbed(up, from: 'H'), 0);
      expect(metresClimbed(ridge, from: 'F'), closeTo(100, 1e-9));
    });
  });

  test('climbPace: 12.5 % less per 1 %, at least half', () {
    expect(climbPace(-3), 1);
    expect(climbPace(0), 1);
    expect(climbPace(1), 0.875);
    expect(climbPace(2), 0.75);
    expect(climbPace(4), 0.5);
    expect(climbPace(10), 0.5);
  });

  group('marching', () {
    // 10 km at 25 km a day.
    const flat = 10 / 25;

    test('uphill takes longer, downhill as on the flat', () {
      expect(daysTo('L', 'H'), closeTo(flat * 2, 1e-9));
      expect(daysTo('H', 'L'), closeTo(flat, 1e-9));
    });

    test('over a ridge: slower only on the way up', () {
      expect(daysTo('L', 'F'), closeTo(flat / 2 / 0.75 + flat / 2, 1e-9));
    });

    test('the army is there when it was said to be', () {
      final sent = orderMove(game('L'), map, 'p1', 'a1', 'H');
      Army after(int minutes) =>
          advance(sent, map, Duration(minutes: minutes)).armies.single;
      // 0.8 days: 1,152 minutes.
      expect(after(1140).moving, isTrue);
      expect(after(1155).provinceId, 'H');
      expect(after(1155).moving, isFalse);
    });

    test('daysToMarch says the same', () {
      expect(daysToMarch(up, 25, from: 'L'), closeTo(daysTo('L', 'H'), 1e-9));
      expect(daysToMarch(up, 25, from: 'H'), closeTo(daysTo('H', 'L'), 1e-9));
      expect(
        daysToMarch(ridge, 25, from: 'L'),
        closeTo(daysTo('L', 'F'), 1e-9),
      );
    });

    test('trains don\'t slow down', () {
      // On 100 km of the same slope, so that the train is worth it.
      final long = GameMap(
        id: 'long',
        name: 'Long',
        provinces: map.provinces,
        roads: [
          for (final height in [0.0, 4000.0])
            Road(
              id: 'to$height',
              provinceA: 'L',
              provinceB: height == 0 ? 'F' : 'H',
              points: const [Point(0, 0), Point(100, 0)],
              heights: [0, height],
            ),
        ],
      );
      final state = game('L').copyWith(
        roads: roadsHeldBy('p1', long),
        railways: {
          for (final r in long.roads)
            r.id: Railway(working: [KmSpan(0, r.length)]),
        },
      );
      double days(String to) {
        final sent = orderMove(state, long, 'p1', 'a1', to);
        return daysToArrive(sent.armies.single, sent, long);
      }

      expect(days('F'), lessThan(100 / 25)); // by train
      expect(days('H'), closeTo(days('F'), 1e-9));
    });
  });

  test('the fastest way goes around a steep road', () {
    MapProvince city(String id, double x, double y, double height) =>
        MapProvince(
          id: id,
          name: id,
          city: Point(x, y),
          terrain: Terrain.plains,
          baseRecruitment: 100,
          height: height,
          isCapital: id == 'L',
        );
    // Straight over a 360 m ridge (9 km at 4 % from L, 1 km down), 10 km; by
    // F on the flat, 14 km.
    final hills = GameMap(
      id: 'hills',
      name: 'Hills',
      provinces: [city('L', 0, 0, 0), city('H', 10, 0, 0), city('F', 5, 5, 0)],
      roads: [
        Road(
          id: 'over',
          provinceA: 'L',
          provinceB: 'H',
          points: const [Point(0, 0), Point(9, 0), Point(10, 0)],
          heights: const [0, 360, 0],
        ),
        Road(
          id: 'lf',
          provinceA: 'L',
          provinceB: 'F',
          points: const [Point(0, 0), Point(5, 5)],
        ),
        Road(
          id: 'fh',
          provinceA: 'F',
          provinceB: 'H',
          points: const [Point(5, 5), Point(10, 0)],
        ),
      ],
    );
    final state = game('L').copyWith(roads: roadsHeldBy('p1', hills));
    // There, it takes as long as 19 flat km; back, only 11.
    final there = orderMove(state, hills, 'p1', 'a1', 'H').armies.single;
    expect([there.roadId, ...there.path], ['lf', 'fh']);
    final back = orderMove(
      state.copyWith(armies: [state.armies.single.enterCity('H')]),
      hills,
      'p1',
      'a1',
      'L',
    ).armies.single;
    expect([back.roadId, ...back.path], ['over']);
  });
}
