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
    isCapital: id != 'T',
  );

  /// Low (0 m) – Top – High, 10 km apart each, in a line. [top]'s height
  /// says how steep `low` climbs to it, [high]'s how `high` comes down to
  /// it (400 m: 4 %).
  GameMap mapWith({double top = 0, double high = 0}) => GameMap(
    id: 'hill',
    name: 'Hill',
    provinces: [city('L', 0, 0), city('T', 10, top), city('H', 20, high)],
    roads: [
      Road(
        id: 'low',
        provinceA: 'L',
        provinceB: 'T',
        points: const [Point(0, 0), Point(10, 0)],
        heights: [0, top],
      ),
      Road(
        id: 'high',
        provinceA: 'H',
        provinceB: 'T',
        points: const [Point(20, 0), Point(10, 0)],
        heights: [high, top],
      ),
    ],
  );

  Army army(
    String id,
    String owner,
    String at, {
    int men = 10000,
    String? cameBy,
    String? roadId,
    double progress = 0,
  }) => Army(
    id: id,
    name: id,
    ownerId: owner,
    units: {'infantry': men},
    provinceId: at,
    cameBy: cameBy,
    roadId: roadId,
    progress: progress,
  );

  /// Westmark (p1, Low) and Eastholm (p2, High), Top being [topOwner]'s,
  /// with [garrison] men in it; with [armies] only.
  GameState game(
    GameMap map,
    List<Army> armies, {
    String topOwner = 'p2',
    int garrison = 0,
  }) {
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'L'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'H'),
      ],
      start: DateTime.utc(1914, 6, 1),
      extraOwners: {'T': topOwner},
    );
    return state.copyWith(
      armies: armies,
      provinces: {
        ...state.provinces,
        'T': state.provinces['T']!.copyWith(garrison: {'infantry': garrison}),
      },
    );
  }

  /// Each side's high ground bonus in the only battle of [state].
  Map<String, double> bonuses(GameState state, GameMap map) {
    final fighting = advance(state, map, Duration.zero);
    return highGround(fighting, map, fighting.battles.single);
  }

  test('highGroundFactor: up to +25 % at 4 %, none below', () {
    expect(highGroundFactor(-4), 1);
    expect(highGroundFactor(0), 1);
    expect(highGroundFactor(2), 1.125);
    expect(highGroundFactor(4), 1.25);
    expect(highGroundFactor(9), 1.25);
  });

  test('heightAt and slopeBetween, along a road', () {
    final road = Road(
      id: 'x',
      provinceA: 'L',
      provinceB: 'T',
      points: const [Point(0, 0), Point(5, 0), Point(10, 0)],
      heights: const [50, 150, 50],
    );
    expect(heightAt(road, 0), 50);
    expect(heightAt(road, 2.5), closeTo(100, 1e-9));
    expect(heightAt(road, 5), closeTo(150, 1e-9));
    expect(heightAt(road, 10), closeTo(50, 1e-9));
    expect(slopeBetween(road, 0, 5), closeTo(2, 1e-9));
    expect(slopeBetween(road, 5, 0), closeTo(-2, 1e-9));
    expect(slopeBetween(road, 2, 8), closeTo(0, 1e-9)); // across the top
    expect(slopeBetween(road, 3, 3), 0);
  });

  group('in a city', () {
    test('an attacker who climbed to it: the defenders have the bonus', () {
      final map = mapWith(top: 400);
      final state = game(map, [
        army('w', 'p1', 'T', cameBy: 'low'),
      ], garrison: 5000);
      final bonus = bonuses(state, map);
      expect(bonus['p2'], closeTo(1.25, 1e-9));
      expect(bonus['p1'], 1);
    });

    test('an attacker who came down on it has the bonus', () {
      final map = mapWith(high: 200);
      final state = game(
        map,
        [army('e', 'p2', 'T', cameBy: 'high')],
        topOwner: 'p1',
        garrison: 5000,
      );
      final bonus = bonuses(state, map);
      expect(bonus['p2'], closeTo(1.125, 1e-9));
      expect(bonus['p1'], 1);
    });

    test('two attacking armies by two roads: averaged by their men', () {
      // `low` climbs at 4 %, `high` is flat.
      final map = mapWith(top: 400, high: 400);
      final state = game(map, [
        army('w', 'p1', 'T', men: 6000, cameBy: 'low'),
        army('w2', 'p1', 'T', men: 2000, cameBy: 'high'),
      ], garrison: 5000);
      expect(bonuses(state, map)['p2'], closeTo(1 + 0.25 * 0.75, 1e-9));
    });

    test('an army raised there, or a flat map: none', () {
      final hill = mapWith(top: 400);
      final raised = game(hill, [army('w', 'p1', 'T')], garrison: 5000);
      expect(bonuses(raised, hill), {'p1': 1.0, 'p2': 1.0});
      final flat = mapWith();
      final came = game(flat, [
        army('w', 'p1', 'T', cameBy: 'low'),
      ], garrison: 5000);
      expect(bonuses(came, flat), {'p1': 1.0, 'p2': 1.0});
    });

    test('the attacker loses more men, the defender as many as before', () {
      Map<String, int> lost(double top) {
        final map = mapWith(top: top);
        final state = game(map, [
          army('w', 'p1', 'T', cameBy: 'low'),
        ], garrison: 10000);
        final after = advance(
          advance(state, map, Duration.zero),
          map,
          const Duration(hours: 1),
        );
        return after.battles.single.lossesTotal;
      }

      final flat = lost(0);
      final steep = lost(400);
      expect(steep['p1']! / flat['p1']!, closeTo(1.25, 0.01));
      expect(steep['p2'], flat['p2']);
    });
  });

  group('the road it came by', () {
    test('marching in, an army remembers it; leaving, it forgets', () {
      final map = mapWith();
      final state = game(map, [army('w', 'p1', 'L')], topOwner: 'p1');
      final there = advance(
        orderMove(state, map, 'p1', 'w', 'T'),
        map,
        const Duration(days: 1),
      );
      expect(there.armies.single.provinceId, 'T');
      expect(there.armies.single.cameBy, 'low');
      final onward = orderMove(there, map, 'p1', 'w', 'L');
      expect(onward.armies.single.cameBy, isNull);
    });

    test('halted by a battle on its way: the road into that city', () {
      final map = mapWith(top: 400);
      var state = game(map, [army('w', 'p1', 'L')], garrison: 5000);
      state = orderMove(state, map, 'p1', 'w', 'H');
      while (state.battles.isEmpty) {
        state = advance(state, map, const Duration(hours: 1));
      }
      expect(state.armies.single.provinceId, 'T');
      expect(state.armies.single.cameBy, 'low');
      expect(
        highGround(state, map, state.battles.single)['p2'],
        closeTo(1.25, 1e-9),
      );
    });

    test('is saved, and missing in older saves', () {
      final map = mapWith();
      final state = game(map, [army('w', 'p1', 'T', cameBy: 'low')]);
      final json = gameStateToJson(state);
      expect(gameStateFromJson(json).armies.single.cameBy, 'low');
      ((json['armies'] as List).single as Map).remove('cameBy');
      expect(gameStateFromJson(json).armies.single.cameBy, isNull);
    });
  });

  group('on a road', () {
    test('the army further up has the bonus', () {
      final map = mapWith(top: 400);
      final state = game(map, [
        army('w', 'p1', 'L', roadId: 'low', progress: 0.4),
        army('e', 'p2', 'T', roadId: 'low', progress: 0.5),
      ]);
      final bonus = bonuses(state, map);
      expect(bonus['p2'], closeTo(1.25, 1e-9));
      expect(bonus['p1'], 1);
    });

    test('an army that comes up behind another is below it', () {
      final map = mapWith(top: 200);
      final state = game(map, [
        army('e', 'p2', 'L', roadId: 'low', progress: 0.5),
        army('w', 'p1', 'L', roadId: 'low', progress: 0.4),
      ]);
      final bonus = bonuses(state, map);
      expect(bonus['p2'], closeTo(1.125, 1e-9));
      expect(bonus['p1'], 1);
    });
  });

  test('a bot attacks uphill only with more men', () {
    /// Where the bot's 10,000 men in Low go, Top having [garrison].
    bool attacks(double top, int garrison) {
      final map = mapWith(top: top);
      var state = game(map, [army('w', 'p1', 'L')], garrison: garrison);
      state = state.copyWith(
        // Nobody in Low to join the army.
        provinces: {
          ...state.provinces,
          'L': state.provinces['L']!.copyWith(garrison: const {}),
        },
        players: [
          for (final p in state.players)
            p.id == 'p1'
                ? const Player(
                    id: 'p1',
                    name: 'Westmark',
                    capitalId: 'L',
                    isBot: true,
                  )
                : p,
        ],
      );
      return botOrders(
        state,
        map,
        'p1',
      ).armies.any((a) => a.id == 'w' && a.moving);
    }

    // The most men it attacks on the flat; morale and city bonus counted.
    final morale = game(mapWith(), []).provinces['T']!.morale / 100;
    final most = (10000 / botAttackRatio / cityBonus / morale).floor();
    expect(attacks(0, most), isTrue);
    expect(attacks(400, most), isFalse);
    expect(attacks(400, (most / 1.25).floor() - 1), isTrue);
  });
}
