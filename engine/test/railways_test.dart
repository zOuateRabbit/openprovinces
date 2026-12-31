import 'dart:convert';

import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();
  final r4 = roadOf(map, 'r4'); // Northwood (B) to Midvale (C), 15 km
  const day = Duration(days: 1);
  const rich = {Resource.money: 100000.0, Resource.materials: 100000.0};

  /// A match without armies: Westmark (p1) owns A, B and [west], Eastholm
  /// (p2) owns E and [east]. The [stations] stand in these cities.
  /// Westmark's railways are of [gauge].
  GameState game({
    RailGauge gauge = RailGauge.standard,
    List<String> west = const ['C'],
    List<String> east = const ['D'],
    List<String> stations = const ['B'],
    Map<Resource, double> stock = rich,
    Railway? railway,
  }) {
    final state = newGame(
      map: map,
      players: [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A', gauge: gauge),
        const Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
      extraOwners: {
        for (final p in ['B', ...west]) p: 'p1',
        for (final p in east) p: 'p2',
      },
    );
    return withRoadControl(
      state.copyWith(
        armies: const [],
        stocks: {'p1': stock, 'p2': rich},
        railways: {'r4': ?railway},
        provinces: {
          for (final MapEntry(:key, :value) in state.provinces.entries)
            key: stations.contains(key)
                ? value.copyWith(buildings: {Building.railwayStation})
                : value,
        },
      ),
      map,
    );
  }

  /// Checks that [spans] are [expected]: each one's start and end, in km.
  void expectSpans(List<KmSpan>? spans, List<(double, double)> expected) {
    expect(spans, hasLength(expected.length));
    for (final (i, s) in spans!.indexed) {
      expect(s.fromKm, closeTo(expected[i].$1, 1e-6));
      expect(s.toKm, closeTo(expected[i].$2, 1e-6));
    }
  }

  List<KmSpan>? working(GameState s) => s.railways['r4']?.working;
  List<KmSpan>? damaged(GameState s) => s.railways['r4']?.damaged;

  /// [state] with r4 held as [stretches], cut where that changed.
  GameState held(GameState state, List<RoadStretch> stretches) => cutRailways(
    state,
    state.copyWith(roads: {...state.roads, 'r4': stretches}),
    map,
  );

  group('laying track', () {
    test('a station lays 5 km a day from its city, along every road', () {
      final state = workOnRailways(game(), map, day);
      expectSpans(working(state), [(0, 5)]);
      expect(state.railways.keys, {for (final r in map.roadsOf('B')) r.id});
    });

    test('two stations build toward each other', () {
      final state = workOnRailways(game(stations: ['B', 'C']), map, day);
      expectSpans(working(state), [(0, 5), (10, 15)]);
      final met = workOnRailways(state, map, day);
      expectSpans(working(met), [(0, 15)]);
      expect(railwayWhole(met, r4), isTrue);
    });

    test('it stops at the next city, with an event', () {
      final state = workOnRailways(game(), map, day * 10);
      expectSpans(working(state), [(0, 15)]);
      final done = state.events.whereType<RailwayFinished>().singleWhere(
        (e) => e.roadId == 'r4',
      );
      expect((done.ownerId, done.repaired), ('p1', false));
      // Midvale has no station: its other roads get no track.
      final beyond = map.roadsOf('C').where((r) => r.otherEnd('C') != 'B');
      expect(
        beyond.where((r) => state.railways.containsKey(r.id)).toSet(),
        beyond.where((r) => [r.provinceA, r.provinceB].contains('B')).toSet(),
      );
      expect(workOnRailways(state, map, day), same(state)); // and costs nothing
    });

    test('only on the stretch its owner holds', () {
      final state = workOnRailways(
        game(west: [], east: ['C', 'D']),
        map,
        day * 10,
      );
      expectSpans(working(state), [(0, 7.5)]);
      expect(
        state.events.whereType<RailwayFinished>().where(
          (e) => e.roadId == 'r4',
        ),
        isEmpty,
      );
    });

    test('each km is paid, and it waits when the stock is short', () {
      final km = map.roadsOf('B').length * 5.0;
      final state = workOnRailways(game(), map, day);
      expect(state.stockOf('p1', Resource.money), closeTo(1e5 - 700 * km, 0.1));
      expect(
        state.stockOf('p1', Resource.materials),
        closeTo(1e5 - 1000 * km, 0.1),
      );

      final short = game(
        stock: {Resource.money: 1e5, Resource.materials: railwayReserve + 2000},
      );
      final waiting = workOnRailways(short, map, day);
      expect(
        waiting.railways.values.fold(
          0.0,
          (n, r) => n + r.working.fold(0.0, (n, s) => n + s.length),
        ),
        closeTo(2, 1e-6),
      );
      expect(
        waiting.stockOf('p1', Resource.materials),
        closeTo(railwayReserve, 1e-6),
      );
      expect(workOnRailways(waiting, map, day), same(waiting));
    });

    test('not while paused, damaged, unpaid, or with an enemy in the city', () {
      final state = game();
      GameState withB(ProvinceState b) =>
          state.copyWith(provinces: {...state.provinces, 'B': b});
      final b = state.provinces['B']!;
      for (final idle in [
        setRailwaysPaused(state, 'p1', 'B', true),
        withB(b.copyWith(damaged: {Building.railwayStation})),
        withB(b.copyWith(unpaid: true)),
        state.copyWith(
          armies: [
            Army(
              id: 'x',
              name: 'X',
              ownerId: 'p2',
              units: const {'infantry': 100},
              provinceId: 'B',
            ),
          ],
        ),
      ]) {
        expect(workOnRailways(idle, map, day), same(idle));
      }
      final resumed = setRailwaysPaused(
        setRailwaysPaused(state, 'p1', 'B', true),
        'p1',
        'B',
        false,
      );
      expectSpans(working(workOnRailways(resumed, map, day)), [(0, 5)]);
    });

    test('only its owner pauses a station, and only where there is one', () {
      expect(
        () => setRailwaysPaused(game(), 'p2', 'B', true),
        throwsStateError,
      );
      expect(
        () => setRailwaysPaused(game(), 'p1', 'A', true),
        throwsStateError,
      );
    });
  });

  group('what a station is doing', () {
    test('working, waiting, paused, stopped, done', () {
      StationWork workOf(GameState s) => stationWork(s, map, 'B')!.work;
      final state = game();
      final roads = map.roadsOf('B').length;
      final now = stationWork(state, map, 'B')!;
      expect(
        (now.work, now.repairing, now.laying),
        (StationWork.working, 0, roads),
      );
      expect(
        railwaysCostPerDay(state, map, 'p1')[Resource.money],
        3500 * roads,
      );
      final poor = game(stock: {Resource.money: 1e5, Resource.materials: 4000});
      expect(workOf(poor), StationWork.waiting);
      expect(railwaysCostPerDay(poor, map, 'p1')[Resource.money], 0);
      expect(
        workOf(setRailwaysPaused(state, 'p1', 'B', true)),
        StationWork.paused,
      );
      expect(
        workOf(
          state.copyWith(
            provinces: {
              ...state.provinces,
              'B': state.provinces['B']!.copyWith(unpaid: true),
            },
          ),
        ),
        StationWork.stopped,
      );
      expect(workOf(workOnRailways(state, map, day * 10)), StationWork.done);
      expect(stationWork(state, map, 'A'), isNull);
    });

    test('a captured station is paused, a city without one is not', () {
      ProvinceState taken(String id) => game().provinces[id]!.takenBy(
        ownerId: 'p2',
        previousOwnerId: 'p1',
        morale: 50,
      );
      expect(taken('B').railwaysPaused, isTrue);
      expect(taken('C').railwaysPaused, isFalse);
    });
  });

  group('damage and repair', () {
    final whole = Railway(working: const [KmSpan(0, 15)]);

    test('track is damaged where the road changes hands', () {
      final cut = held(game(railway: whole), const [
        RoadStretch('p1', 9),
        RoadStretch('p2', 15),
      ]);
      expectSpans(working(cut), [(0, 9)]);
      expectSpans(damaged(cut), [(9, 15)]);
      final event = cut.events.whereType<RailwayCut>().single;
      expect((event.ownerId, event.provinceId), ('p1', 'C'));

      // Taking the road back doesn't mend it.
      final back = held(cut, const [RoadStretch('p1', 15)]);
      expectSpans(working(back), [(0, 9)]);
      expectSpans(damaged(back), [(9, 15)]);
    });

    test('a road changing hands little by little gives one event', () {
      var state = game(railway: whole);
      for (var km = 14.0; km > 9; km--) {
        state = held(state, [
          RoadStretch('p1', km),
          const RoadStretch('p2', 15),
        ]);
      }
      expectSpans(damaged(state), [(10, 15)]);
      expect(state.events.whereType<RailwayCut>(), hasLength(1));
    });

    test('where there is no track, nothing is damaged', () {
      final cut = held(
        game(railway: Railway(working: const [KmSpan(0, 5)])),
        const [RoadStretch('p1', 9), RoadStretch('p2', 15)],
      );
      expectSpans(working(cut), [(0, 5)]);
      expect(damaged(cut), isEmpty);
      expect(cut.events.whereType<RailwayCut>(), isEmpty);
    });

    test('repairs come first, at a quarter of the price and time', () {
      final broken = game(
        // Only r4 has work left near Northwood: 5 km damaged, 5 missing.
        railway: Railway(
          working: const [KmSpan(0, 5)],
          damaged: const [KmSpan(5, 10)],
        ),
      );
      final others = {
        for (final r in map.roadsOf('B'))
          if (r.id != 'r4') r.id: Railway(working: [KmSpan(0, r.length)]),
      };
      final start = broken.copyWith(railways: {...broken.railways, ...others});
      final quarter = workOnRailways(start, map, day ~/ 4);
      expectSpans(working(quarter), [(0, 10)]);
      expect(damaged(quarter), isEmpty);
      expect(
        quarter.stockOf('p1', Resource.money),
        closeTo(1e5 - 5 * 175, 0.1),
      );
      // A quarter of a day for the repair, the rest to lay 3.75 km.
      expectSpans(working(workOnRailways(start, map, day)), [(0, 13.75)]);
    });

    test('a line all repaired gives an event', () {
      final state = workOnRailways(
        game(
          railway: Railway(
            working: const [KmSpan(0, 12)],
            damaged: const [KmSpan(12, 15)],
          ),
        ),
        map,
        day,
      );
      final done = state.events.whereType<RailwayFinished>().singleWhere(
        (e) => e.roadId == 'r4',
      );
      expect(done.repaired, isTrue);
    });
  });

  group('gauges', () {
    List<KmSpan>? wide(GameState s) => s.railways['r4']?.wide;
    Iterable<RailwayFinished> finished(GameState s) =>
        s.events.whereType<RailwayFinished>().where((e) => e.roadId == 'r4');

    /// Northwood (B) with only r4 left to work on, where [railway] is.
    GameState only(Railway railway, {bool convert = false}) {
      final state = game();
      return setConvertsTrack(
        state.copyWith(
          railways: {
            for (final r in map.roadsOf('B'))
              r.id: Railway(working: [KmSpan(0, r.length)]),
            'r4': railway,
          },
        ),
        'p1',
        'B',
        convert,
      );
    }

    test('a nation lays track of its own gauge', () {
      final state = workOnRailways(game(gauge: RailGauge.wide), map, day);
      expectSpans(working(state), [(0, 5)]);
      expectSpans(wide(state), [(0, 5)]);
      expect(stationWork(state, map, 'B')!.otherGaugeKm, 0);
      expectSpans(wide(workOnRailways(game(), map, day)), []);
    });

    final other = Railway(
      working: const [KmSpan(0, 3)],
      damaged: const [KmSpan(3, 6)],
      wide: const [KmSpan(0, 6)],
    );

    test('kept track is repaired as it is, then its own goes on', () {
      final start = only(other);
      final report = stationWork(start, map, 'B')!;
      expect(report.otherGaugeKm, closeTo(6, 1e-6));
      expect((report.repairing, report.converting), (1, 0));
      final state = workOnRailways(start, map, day);
      // 3 km repaired in 0.15 day, then 4.25 km laid.
      expectSpans(working(state), [(0, 10.25)]);
      expectSpans(wide(state), [(0, 6)]);
    });

    test('converting: working or damaged, at half the price and time', () {
      final start = only(other, convert: true);
      final report = stationWork(start, map, 'B')!;
      expect((report.repairing, report.converting), (0, 1));
      final state = workOnRailways(start, map, day ~/ 2);
      expectSpans(working(state), [(0, 5)]);
      expectSpans(damaged(state), [(5, 6)]);
      expectSpans(wide(state), [(5, 6)]);
      expect(state.stockOf('p1', Resource.money), closeTo(1e5 - 5 * 350, 0.1));
    });

    test('a wide nation converts standard track', () {
      final state = game(
        gauge: RailGauge.wide,
        railway: Railway(working: const [KmSpan(0, 15)]),
      );
      final later = workOnRailways(
        setConvertsTrack(state, 'p1', 'B', true),
        map,
        day,
      );
      expectSpans(working(later), [(0, 15)]);
      expectSpans(wide(later), [(0, 10)]);
    });

    test('it repairs, then converts, then lays', () {
      final start = only(
        Railway(
          working: const [KmSpan(4, 8)],
          damaged: const [KmSpan(0, 4)],
          wide: const [KmSpan(4, 8)],
        ),
        convert: true,
      );
      // 0.2 day for 4 km repaired, 0.4 for 4 converted, 0.4 for 2 laid.
      final state = workOnRailways(start, map, day);
      expectSpans(working(state), [(0, 10)]);
      expectSpans(wide(state), []);
    });

    test('one event once a line is all converted', () {
      final line = Railway(
        working: const [KmSpan(0, 15)],
        wide: const [KmSpan(10, 15)],
      );
      expect(finished(workOnRailways(only(line), map, day)), isEmpty);
      final partway = workOnRailways(only(line, convert: true), map, day ~/ 4);
      expect(finished(partway), isEmpty);
      final done = workOnRailways(partway, map, day);
      expect(finished(done).single.converted, isTrue);
      expect(finished(workOnRailways(done, map, day)), hasLength(1));
    });

    test('cut track keeps its gauge', () {
      final cut = held(only(other), const [
        RoadStretch('p1', 2),
        RoadStretch('p2', 15),
      ]);
      expectSpans(damaged(cut), [(2, 6)]);
      expectSpans(wide(cut), [(0, 6)]);
    });

    test('only the owner of a station chooses, and a new one keeps', () {
      final state = game();
      expect(() => setConvertsTrack(state, 'p2', 'B', true), throwsStateError);
      expect(() => setConvertsTrack(state, 'p1', 'A', true), throwsStateError);
      final taken = setConvertsTrack(state, 'p1', 'B', true).provinces['B']!
          .takenBy(ownerId: 'p2', previousOwnerId: 'p1', morale: 50);
      expect(taken.convertsTrack, isFalse);
    });

    test('are saved, and standard in older saves', () {
      final state = setConvertsTrack(
        game(gauge: RailGauge.wide, railway: other),
        'p1',
        'B',
        true,
      );
      final json = jsonDecode(
        jsonEncode(gameStateToJson(state)),
      ) as Map<String, dynamic>;
      final loaded = gameStateFromJson(json);
      expect(gaugeOf(loaded, 'p1'), RailGauge.wide);
      expect(gaugeOf(loaded, 'p2'), RailGauge.standard);
      expect(loaded.provinces['B']!.convertsTrack, isTrue);
      expectSpans(wide(loaded), [(0, 6)]);

      for (final p in json['players'] as List) {
        (p as Map).remove('gauge');
      }
      for (final p in (json['provinces'] as Map).values) {
        (p as Map).remove('convertsTrack');
      }
      for (final r in (json['railways'] as Map).values) {
        (r as Map).remove('wide');
      }
      final old = gameStateFromJson(json);
      expect(gaugeOf(old, 'p1'), RailGauge.standard);
      expect(old.provinces['B']!.convertsTrack, isFalse);
      expectSpans(wide(old), []);
    });
  });

  test('advancing in small steps or a big one lays the same track', () {
    var small = game();
    for (var i = 0; i < 24 * 60; i++) {
      small = advance(small, map, const Duration(minutes: 1));
    }
    final big = advance(game(), map, day);
    expectSpans(working(big), [(0, 5)]);
    expectSpans(working(small), [(0, 5)]);
  });

  test('a captured city: its line is cut as its roads change hands', () {
    final state = game(
      stations: const [],
      railway: Railway(working: const [KmSpan(0, 15)]),
    );
    final taken = state.copyWith(
      provinces: {
        ...state.provinces,
        'C': state.provinces['C']!.takenBy(
          ownerId: 'p2',
          previousOwnerId: 'p1',
          morale: 50,
        ),
      },
    );
    final later = advance(taken, map, day);
    expectSpans(working(later), [(0, 10)]);
    expectSpans(damaged(later), [(10, 15)]);
  });

  test('railways are saved, and missing in older saves', () {
    final state = setRailwaysPaused(
      game(
        railway: Railway(
          working: const [KmSpan(0, 5)],
          damaged: const [KmSpan(6, 9)],
        ),
      ),
      'p1',
      'B',
      true,
    );
    final json =
        jsonDecode(jsonEncode(gameStateToJson(state))) as Map<String, dynamic>;
    final loaded = gameStateFromJson(json);
    expectSpans(working(loaded), [(0, 5)]);
    expectSpans(damaged(loaded), [(6, 9)]);
    expect(loaded.provinces['B']!.railwaysPaused, isTrue);

    json.remove('railways');
    for (final p in (json['provinces'] as Map).values) {
      (p as Map).remove('railwaysPaused');
    }
    final old = gameStateFromJson(json);
    expect(old.railways, isEmpty);
    expect(old.provinces['B']!.railwaysPaused, isFalse);
  });
}
