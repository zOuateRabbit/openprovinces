import 'package:engine/engine.dart';
import 'package:test/test.dart';

void main() {
  MapProvince city(String id, double x, double height) => MapProvince(
    id: id,
    name: id,
    city: Point(x, 0),
    terrain: Terrain.plains,
    baseRecruitment: 0,
    height: height,
    isCapital: true,
  );

  /// Low (0 m) to Top (400 m), 20 km apart: 20 m up every km.
  final map = GameMap(
    id: 'hill',
    name: 'Hill',
    provinces: [city('L', 0, 0), city('T', 20, 400)],
    roads: [
      Road(
        id: 'up',
        provinceA: 'L',
        provinceB: 'T',
        points: const [Point(0, 0), Point(20, 0)],
        heights: const [0, 400],
      ),
    ],
  );

  const top = BombardTarget(provinceId: 'T');
  const low = BombardTarget(provinceId: 'L');

  /// Westmark (p1) has Low, Eastholm (p2) has Top, 1,000 men in each; and
  /// one army of 1,000 men and 5 guns, [owner]'s: in its own city, or [km]
  /// up the road.
  GameState game(String owner, {double? km}) {
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'L'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'T'),
      ],
      start: DateTime.utc(1914, 6, 1),
    );
    return state.copyWith(
      provinces: {
        for (final MapEntry(:key, :value) in state.provinces.entries)
          key: value.copyWith(garrison: const {'infantry': 1000}),
      },
      armies: [
        Army(
          id: 'g',
          name: 'Guns',
          ownerId: owner,
          units: const {'infantry': 1000},
          guns: 5,
          fireMode: FireMode.atWill,
          provinceId: km != null || owner == 'p1' ? 'L' : 'T',
          roadId: km == null ? null : 'up',
          progress: (km ?? 0) / 20,
        ),
      ],
    );
  }

  test('gunRangeAt: 1 km per 100 m, from 9 to 15 km', () {
    expect(gunRangeAt(0), 12);
    expect(gunRangeAt(150), 13.5);
    expect(gunRangeAt(300), 15);
    expect(gunRangeAt(900), 15);
    expect(gunRangeAt(-100), 11);
    expect(gunRangeAt(-900), 9);
  });

  test('rangeFactor falls to none at that range', () {
    expect(rangeFactor(6, range: 15), closeTo(0.6, 1e-9));
    expect(rangeFactor(13, range: 15), greaterThan(0));
    expect(rangeFactor(9, range: 9), 0);
  });

  test('guns above reach further than guns below', () {
    // At 14 km up (280 m), Low is 14 km away: 14.8 km of range.
    final above = game('p2', km: 14);
    final target = targetsInRange(above, map, above.armies.single).single;
    expect(target.provinceId, 'L');
    expect(target.km, closeTo(14, 1e-9));
    expect(target.range, closeTo(14.8, 1e-9));
    // At 10 km up (200 m), Top is 10 km away: only 10 km of range.
    final below = game('p1', km: 10);
    expect(targetsInRange(below, map, below.armies.single), isEmpty);
    // 9 km away, they reach it, by little.
    final nearer = game('p1', km: 11);
    expect(
      targetsInRange(nearer, map, nearer.armies.single).single.range,
      closeTo(10.2, 1e-9),
    );
  });

  test('they fire that far, and the barrage keeps its range', () {
    final state = advance(game('p2', km: 13), map, const Duration(hours: 1));
    final barrage = barrageOf(state, 'g')!;
    expect(barrage.provinceId, 'L');
    expect(barrage.range, closeTo(14.6, 1e-9));
    final json = gameStateToJson(state);
    expect(gameStateFromJson(json).barrages.single.range, barrage.range);
    // Saved before heights: on the flat.
    ((json['barrages'] as List).single as Map).remove('range');
    expect(gameStateFromJson(json).barrages.single.range, gunRangeKm);
  });

  group('reachOn: the stretch of a road guns reach', () {
    final up = map.road('up');

    test('further down than up', () {
      // From 10 km (200 m): at d km, the range is 12 km ± 0.2 d.
      final span = reachOn(up, const Point(10, 0), 200).single;
      expect(span.fromKm, 0); // 15 km down: the whole way
      expect(span.toKm, closeTo(20, 0.01)); // 10 km up, just
      // From the top: 14.99 km down, then the most, 15.
      final down = reachOn(up, const Point(20, 0), 400).single;
      expect(down.fromKm, closeTo(5, 0.01));
      expect(down.toKm, 20);
      // From the bottom: d = 12 - 0.2 d.
      final climb = reachOn(up, const Point(0, 0), 0).single;
      expect(climb.fromKm, 0);
      expect(climb.toKm, closeTo(10, 0.01));
    });

    test('from beside it, both ends out of range; or all of it', () {
      final span = reachOn(up, const Point(10, 11), 200).single;
      expect(span.fromKm, greaterThan(0));
      expect(span.toKm, lessThan(20));
      expect(reachOn(up, const Point(10, 30), 200), isEmpty);
    });
  });

  group('bombard', () {
    test('farthestBombard: further from above, closer from below', () {
      expect(farthestBombard(game('p1'), map, low), 14);
      expect(farthestBombard(game('p1'), map, top), 9.5);
    });

    test('downhill: from 14 km, beyond the flat range', () {
      final state = game('p2');
      final from = bombardFrom(state, map, state.armies.single, low, 14)!;
      expect(from.km, closeTo(14, 1e-9));
      expect(from.range, closeTo(14.8, 1e-9));
      var sent = orderBombard(state, map, 'p2', 'g', low, 14);
      sent = advance(sent, map, const Duration(days: 1));
      expect(sent.armies.single.moving, isFalse);
      expect(barrageOf(sent, 'g')!.provinceId, 'L');
    });

    test('uphill: too far to reach, it goes closer', () {
      final state = game('p1');
      final from = bombardFrom(state, map, state.armies.single, top, 11.5)!;
      expect(from.km, closeTo(9.5, 1e-9));
      expect(from.range, closeTo(10.1, 1e-9));
      var sent = orderBombard(state, map, 'p1', 'g', top, 11.5);
      sent = advance(sent, map, const Duration(days: 2));
      expect(sent.armies.single.moving, isFalse);
      expect(barrageOf(sent, 'g')!.provinceId, 'T');
    });

    test('close enough but out of reach, it moves up', () {
      // 11 km from Top, asked for 11.5: its guns only reach 9.8 km there.
      final sent = orderBombard(game('p1', km: 9), map, 'p1', 'g', top, 11.5);
      expect(sent.armies.single.moving, isTrue);
      expect(sent.armies.single.stopKm, closeTo(10.5, 1e-9));
      // At 5 km, it stays.
      final stays = orderBombard(game('p1', km: 15), map, 'p1', 'g', top, 11);
      expect(stays.armies.single.moving, isFalse);
    });
  });
}
