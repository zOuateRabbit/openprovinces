import 'dart:convert';

import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();
  const hour = Duration(hours: 1);

  /// Working track all along each of [roads].
  Map<String, Railway> track(List<String> roads) => {
    for (final id in roads)
      id: Railway(working: [KmSpan(0, map.road(id).length)]),
  };

  /// Westmark (p1) holds everything, with [railways] and a station in each
  /// of [stations] (paused: they lay no more track). Its army is in A, with
  /// [guns].
  GameState game({
    Map<String, Railway> railways = const {},
    List<String> stations = const [],
    int guns = 0,
  }) {
    final state = allWestmark(map);
    return state.copyWith(
      roads: roadsHeldBy('p1', map),
      railways: railways,
      armies: [
        Army(
          id: 'a1',
          name: '1st Army',
          ownerId: 'p1',
          units: const {'infantry': 1000},
          guns: guns,
          provinceId: 'A',
        ),
      ],
      provinces: {
        for (final MapEntry(:key, :value) in state.provinces.entries)
          key: stations.contains(key)
              ? value.copyWith(
                  buildings: {Building.railwayStation},
                  railwaysPaused: true,
                )
              : value,
      },
    );
  }

  Army army(GameState s) => s.armies.firstWhere((a) => a.id == 'a1');

  GameState withArmy(GameState s, Army a) =>
      s.copyWith(armies: [for (final x in s.armies) x.id == a.id ? a : x]);

  /// The hours [state]'s army takes to [destination], once sent there.
  double hoursTo(GameState state, String destination) {
    final sent = orderMove(state, map, 'p1', 'a1', destination);
    return daysToArrive(army(sent), sent, map) * 24;
  }

  // r2: Westmark (A) to Midvale (C), r7: Midvale to Eastholm (E), 15 km each.

  group('how long it takes', () {
    test('no track: on foot', () {
      expect(hoursTo(game(), 'C'), closeTo(14.4, 1e-6));
    });

    test('boarding takes 6 hours, 2 in a city with a station', () {
      final line = track(['r2']);
      expect(hoursTo(game(railways: line), 'C'), closeTo(6 + 4.8, 1e-6));
      expect(
        hoursTo(game(railways: line, stations: ['A']), 'C'),
        closeTo(2 + 4.8, 1e-6),
      );
    });

    test('a damaged station is no better than none', () {
      final state = game(railways: track(['r2']), stations: ['A']);
      final damaged = state.copyWith(
        provinces: {
          ...state.provinces,
          'A': state.provinces['A']!.copyWith(
            damaged: {Building.railwayStation},
          ),
        },
      );
      expect(hoursTo(damaged, 'C'), closeTo(10.8, 1e-6));
    });

    test('through a city on the same train', () {
      expect(
        hoursTo(game(railways: track(['r2', 'r7'])), 'E'),
        closeTo(6 + 9.6, 1e-6),
      );
    });

    test('guns ride as fast as men', () {
      expect(hoursTo(game(guns: 5), 'C'), closeTo(24, 1e-6));
      expect(
        hoursTo(game(guns: 5, railways: track(['r2'])), 'C'),
        closeTo(10.8, 1e-6),
      );
    });

    test('a short way: it walks', () {
      final state = game(railways: track(['r2']));
      final near = orderMoveTo(state, map, 'p1', 'a1', 'r2', 5);
      expect(daysToArrive(army(near), near, map) * 24, closeTo(4.8, 1e-6));
      expect(army(advance(near, map, hour)).train, isNull);
    });

    test('it walks to a station when boarding there is faster', () {
      // 3 km from Midvale, whose station boards in 2 hours, rather than 6
      // where it stands.
      final state = game(railways: track(['r2', 'r7']), stations: ['C']);
      final near = withArmy(
        state,
        army(state)
            .startRoad('r2', const [])
            .copyWith(progress: 12 / 15, moving: false),
      );
      expect(hoursTo(near, 'E'), closeTo(2.88 + 2 + 4.8, 1e-6));
    });

    test('damaged or lost track: off the train, and on foot', () {
      final broken = game(
        railways: {
          'r2': Railway(
            working: const [KmSpan(0, 12)],
            damaged: const [KmSpan(12, 15)],
          ),
        },
      );
      expect(hoursTo(broken, 'C'), closeTo(6 + 12 / 75 * 24 + 2.88, 1e-6));
      final state = game(railways: track(['r2']));
      final lost = state.copyWith(
        roads: {
          ...state.roads,
          'r2': const [RoadStretch('p1', 12), RoadStretch('p2', 15)],
        },
      );
      // The last 3 km at 80 %.
      expect(hoursTo(lost, 'C'), closeTo(6 + 12 / 75 * 24 + 3.6, 1e-6));
    });

    test('a rounding hair without track doesn\'t stop the train', () {
      final state = game(
        railways: {
          'r2': Railway(working: const [KmSpan(0, 14.9999999)]),
          'r7': Railway(working: const [KmSpan(0.0000001, 15)]),
        },
      );
      expect(hoursTo(state, 'E'), closeTo(15.6, 1e-3));
    });

    test('a broken army flees on foot', () {
      final state = game(railways: track(['r2']));
      final broken = withArmy(state, army(state).copyWith(morale: 10));
      expect(hoursTo(broken, 'C'), closeTo(14.4, 1e-6));
    });
  });

  test('the route takes the railway, even if it is longer', () {
    // From D, straight to E is 24.8 km; through Midvale, 30 km.
    GameState from(GameState s) =>
        withArmy(s, army(s).enterCity('D')); // its city: Southfen
    List<String> way(GameState s) {
      final sent = army(orderMove(from(s), map, 'p1', 'a1', 'E'));
      return [sent.roadId!, ...sent.path];
    }

    expect(way(game()), ['r8']);
    expect(way(game(railways: track(['r5', 'r7']))), ['r5', 'r7']);
  });

  group('on the way', () {
    test('it boards, rides, passes a city and arrives', () {
      final sent = orderMove(
        game(railways: track(['r2', 'r7'])),
        map,
        'p1',
        'a1',
        'E',
      );
      final boarding = advance(sent, map, hour * 2);
      expect(army(boarding).train, closeTo(4 / 24, 1e-9));
      expect(army(boarding).progress, 0);
      expect(army(boarding).moving, isTrue);

      final riding = advance(boarding, map, hour * 5);
      expect(army(riding).train, 0);
      expect(army(riding).progress * 15, closeTo(75 / 24, 1e-6));

      final past = advance(riding, map, hour * 5); // Midvale was at 10h48
      expect((army(past).provinceId, army(past).roadId), ('C', 'r7'));
      expect(army(past).train, 0);

      final there = advance(past, map, hour * 4);
      expect((army(there).provinceId, army(there).moving), ('E', false));
      expect(army(there).train, isNull);
    });

    test('in short steps, it arrives at the same time', () {
      var state = orderMove(
        game(railways: track(['r2', 'r7']), stations: ['A']),
        map,
        'p1',
        'a1',
        'E',
      );
      // 2 h to board, 9 h 36 to ride: 11 h 36.
      for (var minute = 0; minute < 11 * 60 + 35; minute++) {
        state = advance(state, map, const Duration(minutes: 1));
      }
      expect(army(state).moving, isTrue);
      state = advance(state, map, const Duration(minutes: 2));
      expect(army(state).provinceId, 'E');
      expect(army(state).moving, isFalse);
    });

    test('its stops: it stays on the train through them', () {
      var state = orderMove(
        game(railways: track(['r2', 'r7'])),
        map,
        'p1',
        'a1',
        'C',
      );
      state = orderAddStop(state, map, 'p1', 'a1', const Waypoint.city('E'));
      expect(
        plannedDaysToArrive(army(state), state, map) * 24,
        closeTo(15.6, 1e-6),
      );
      final later = advance(state, map, hour * 13);
      expect((army(later).roadId, army(later).train), ('r7', 0));
    });

    test('Stop: it gets off, and boards again to go on', () {
      final sent = orderMove(
        game(railways: track(['r2', 'r7'])),
        map,
        'p1',
        'a1',
        'E',
      );
      final stopped = orderStop(advance(sent, map, hour * 8), 'p1', 'a1');
      expect(army(stopped).train, isNull);
      final again = advance(
        orderMove(stopped, map, 'p1', 'a1', 'E'),
        map,
        hour,
      );
      expect(army(again).train, closeTo(5 / 24, 1e-6));
    });

    test('a new order: on ahead it stays on the train, to turn back it '
        'gets off', () {
      final riding = advance(
        orderMove(game(railways: track(['r2', 'r7'])), map, 'p1', 'a1', 'C'),
        map,
        hour * 8,
      );
      expect(army(orderMove(riding, map, 'p1', 'a1', 'E')).train, 0);
      final back = army(orderMove(riding, map, 'p1', 'a1', 'A'));
      expect((back.provinceId, back.train), ('C', null));
    });

    test('a forced march costs nothing on the train', () {
      var state = orderMove(
        game(railways: track(['r2', 'r7'])),
        map,
        'p1',
        'a1',
        'E',
      );
      state = setForcedMarch(state, 'p1', 'a1', true);
      expect(daysToArrive(army(state), state, map) * 24, closeTo(15.6, 1e-6));
      final later = advance(state, map, hour * 10);
      expect(army(later).morale, 100);
      expect(army(later).forcedMarch, isTrue);
      expect(army(advance(later, map, hour * 10)).forcedMarch, isFalse);
    });

    test('an enemy on the road: it stops where they meet, and fights', () {
      final state = game(railways: track(['r2']));
      final enemy = Army(
        id: 'x',
        name: 'X',
        ownerId: 'p2',
        units: const {'infantry': 1000},
        provinceId: 'A',
        roadId: 'r2',
        progress: 10 / 15,
      );
      final sent = orderMove(
        state.copyWith(
          players: [
            ...state.players,
            const Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
          ],
          armies: [...state.armies, enemy],
        ),
        map,
        'p1',
        'a1',
        'C',
      );
      final reach = 2 * roadReachKm(1000);
      final meetsAt = 6 + (10 - reach) / 75 * 24;
      final before = advance(sent, map, hour * (meetsAt - 0.1));
      expect(before.battles, isEmpty);
      final after = advance(before, map, hour * 0.2);
      expect(after.battles.single.roadId, 'r2');
      expect(army(after).progress * 15, closeTo(10 - reach, 1e-3));
      expect((army(after).train, army(after).moving), (null, false));
    });
  });

  group('where the track changes gauge', () {
    // Midvale to Eastholm is wide, Westmark to Midvale is not.
    Railway wideFrom(double km) =>
        Railway(working: const [KmSpan(0, 15)], wide: [KmSpan(km, 15)]);
    final atMidvale = {
      ...track(['r2']),
      'r7': wideFrom(0),
    };
    final midRoad = {'r2': wideFrom(12), 'r7': wideFrom(0)};

    test('in a city, it boards again: 2 hours with a station, 6 without', () {
      expect(hoursTo(game(railways: atMidvale), 'E'), closeTo(21.6, 1e-6));
      final station = game(railways: atMidvale, stations: ['C']);
      expect(hoursTo(station, 'E'), closeTo(6 + 4.8 + 2 + 4.8, 1e-6));
      final way = findPath(station, map, army(station), 'A', 'E')!;
      expect(way.days * 24, closeTo(17.6, 1e-6));
    });

    test('along the road, in 6 hours', () {
      final state = game(railways: midRoad);
      expect(hoursTo(state, 'E'), closeTo(6 + 3.84 + 6 + 5.76, 1e-6));
      final sent = orderMove(state, map, 'p1', 'a1', 'E');
      // The first train gets there after 9.84 hours.
      final changing = army(advance(sent, map, hour * 10.84));
      expect(changing.train, closeTo(5 / 24, 1e-6));
      expect(changing.trainGauge, RailGauge.wide);
      expect(changing.progress, closeTo(0.8, 1e-6));
      final riding = army(advance(sent, map, hour * 16.5));
      expect((riding.train, riding.trainGauge), (0, RailGauge.wide));
    });

    test('it walks to the second train if boarding twice is slower', () {
      final state = game(railways: {...midRoad, 'r2': wideFrom(7.5)});
      expect(hoursTo(state, 'E'), closeTo(7.2 + 6 + 7.2, 1e-6));
    });

    test('in short steps, it arrives at the same time', () {
      var state = orderMove(game(railways: midRoad), map, 'p1', 'a1', 'E');
      for (var minute = 0; minute < 21 * 60 + 35; minute++) {
        state = advance(state, map, const Duration(minutes: 1));
      }
      expect(army(state).moving, isTrue);
      state = advance(state, map, const Duration(minutes: 2));
      expect((army(state).provinceId, army(state).moving), ('E', false));
    });

    test('a new order, or a stop, counts the change too', () {
      final sent = orderMove(
        game(railways: atMidvale, stations: ['C']),
        map,
        'p1',
        'a1',
        'C',
      );
      final riding = advance(sent, map, hour * 8);
      final on = orderMove(riding, map, 'p1', 'a1', 'E');
      expect(daysToArrive(army(on), on, map) * 24, closeTo(9.6, 1e-6));
      final stop = orderAddStop(
        riding,
        map,
        'p1',
        'a1',
        const Waypoint.city('E'),
      );
      expect(
        plannedDaysToArrive(army(stop), stop, map) * 24,
        closeTo(9.6, 1e-6),
      );
    });

    test('the same wide train goes on through cities', () {
      final all = {'r2': wideFrom(0), 'r7': wideFrom(0)};
      expect(hoursTo(game(railways: all), 'E'), closeTo(15.6, 1e-6));
      final sent = orderMove(game(railways: all), map, 'p1', 'a1', 'E');
      final later = army(advance(sent, map, hour * 12));
      expect((later.roadId, later.train), ('r7', 0));
      final json = gameStateToJson(advance(sent, map, hour * 12));
      final loaded = gameStateFromJson(
        jsonDecode(jsonEncode(json)) as Map<String, dynamic>,
      );
      expect(army(loaded).trainGauge, RailGauge.wide);
    });
  });

  test('a train is saved, and missing in older saves', () {
    final riding = advance(
      orderMove(game(railways: track(['r2'])), map, 'p1', 'a1', 'C'),
      map,
      hour * 2,
    );
    final json =
        jsonDecode(jsonEncode(gameStateToJson(riding))) as Map<String, dynamic>;
    expect(army(gameStateFromJson(json)).train, army(riding).train);
    for (final a in json['armies'] as List) {
      (a as Map).remove('train');
    }
    expect(army(gameStateFromJson(json)).train, isNull);
  });
}
