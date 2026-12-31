import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// Working track all along [road], of the wide gauge if [wide].
  Railway whole(String road, {bool wide = false}) {
    final all = [KmSpan(0, map.road(road).length)];
    return Railway(working: all, wide: wide ? all : const []);
  }

  /// Westmark (p1) owns A (its capital), B and C, Eastholm (p2) the rest,
  /// without armies; with these [railways].
  GameState game(Map<String, Railway> railways) => withRoadControl(
    newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
      extraOwners: {'B': 'p1', 'C': 'p1', 'D': 'p2'},
    ).copyWith(armies: const [], railways: railways),
    map,
  );

  Map<String, RailLink> links(GameState s) => railLinks(s, map, 'p1');

  /// r1 joins A and B, r4 B and C, r2 A and C.
  final chain = {'r1': whole('r1'), 'r4': whole('r4')};

  GameState owned(GameState s, String city, String? owner) => s.copyWith(
    provinces: {
      ...s.provinces,
      city: ProvinceState(ownerId: owner, morale: 100),
    },
  );

  group('railLinks', () {
    test('no track: none', () => expect(links(game(const {})), isEmpty));

    test('a city, and the one behind it', () {
      expect(links(game({'r1': whole('r1')})), {'B': RailLink.direct});
      expect(links(game(chain)), {'B': RailLink.direct, 'C': RailLink.direct});
      // Track that doesn't reach the capital links nothing.
      expect(links(game({'r4': whole('r4')})), isEmpty);
    });

    test('unfinished or damaged track: not linked, nor what is behind', () {
      final half = Railway(working: const [KmSpan(0, 5)]);
      expect(links(game({...chain, 'r1': half})), isEmpty);
      final length = map.road('r4').length;
      final cut = Railway(
        working: [const KmSpan(0, 5), KmSpan(6, length)],
        damaged: const [KmSpan(5, 6)],
      );
      expect(links(game({...chain, 'r4': cut})), {'B': RailLink.direct});
    });

    test('a stretch held by the enemy breaks it', () {
      final state = game(chain);
      final length = map.road('r4').length;
      final raided = state.copyWith(
        roads: {
          ...state.roads,
          'r4': [
            const RoadStretch('p1', 5),
            const RoadStretch('p2', 6),
            RoadStretch('p1', length),
          ],
        },
      );
      expect(links(raided), {'B': RailLink.direct});
    });

    test('a city on the way lost, or the capital: broken', () {
      expect(links(owned(game(chain), 'B', 'p2')), isEmpty);
      expect(links(owned(game(chain), 'A', 'p2')), isEmpty);
    });

    test('another gauge on the way: changing trains', () {
      final mixed = {'r1': whole('r1'), 'r4': whole('r4', wide: true)};
      expect(links(game(mixed)), {
        'B': RailLink.direct,
        'C': RailLink.changing,
      });
      // Of the enemy's gauge, but all the way: direct.
      expect(links(game({'r1': whole('r1', wide: true)})), {
        'B': RailLink.direct,
      });
      // Another way of one gauge counts instead.
      expect(links(game({...mixed, 'r2': whole('r2')})), {
        'B': RailLink.direct,
        'C': RailLink.direct,
      });
    });
  });

  group('production', () {
    double materials(GameState s, String city) =>
        productionPerDay(s, map, city)[Resource.materials]!;

    test('a linked city +25 %, the capital +5 % for each', () {
      final without = game(const {});
      final linked = game(chain);
      expect(materials(linked, 'B') / materials(without, 'B'), 1.25);
      expect(
        materials(linked, 'A') / materials(without, 'A'),
        closeTo(1.1, 1e-9),
      );
      final before = nationalProductionPerDay(without, map, 'p1');
      final after = nationalProductionPerDay(linked, map, 'p1');
      for (final r in Resource.values) {
        expect(after[r], greaterThan(before[r]!));
      }
      // Eastholm has none of it.
      expect(
        nationalProductionPerDay(linked, map, 'p2'),
        nationalProductionPerDay(without, map, 'p2'),
      );
    });

    test('half of it when changing trains', () {
      final factors = railLinkFactors(
        game({'r1': whole('r1'), 'r4': whole('r4', wide: true)}),
        map,
        'p1',
      );
      expect(factors['B'], 1.25);
      expect(factors['C'], 1.125);
      expect(factors['A'], closeTo(1.075, 1e-9));
    });

    test('recruits stay the same', () {
      final recruits = recruitsPerDay(game(const {}), map, 'A');
      expect(recruits, greaterThan(0));
      expect(recruitsPerDay(game(chain), map, 'A'), recruits);
    });
  });
}
