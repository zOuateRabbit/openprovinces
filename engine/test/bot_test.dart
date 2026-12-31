import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// Westmark (p1, A) against the bot Eastholm (p2, E); every other city
  /// neutral and empty. Each capital holds a 1st Army of 10,000 and a
  /// garrison of [garrison].
  GameState game({int garrison = 0}) => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E', isBot: true),
    ],
    start: DateTime.utc(1914, 6, 1),
    startingGarrison: garrison,
  );

  /// [state] with [id] given to Westmark, with [men] in its garrison.
  GameState give(GameState state, String id, int men) => state.copyWith(
    provinces: {
      ...state.provinces,
      id: ProvinceState(ownerId: 'p1', garrison: {'infantry': men}),
    },
  );

  Army eastArmy(GameState state) =>
      state.armies.firstWhere((a) => a.id == 'army-2');

  group('expand', () {
    test('an idle army marches to the nearest free city', () {
      final after = botOrders(game(), map, 'p2');
      expect(eastArmy(after).moving, isTrue);
      expect(destinationOf(eastArmy(after), map), 'C'); // Midvale: 50 km
    });

    test('two armies never pick the same city', () {
      final start = game();
      final second = eastArmy(start).copyWith(id: 'army-3', name: '2nd Army');
      final after = botOrders(
        start.copyWith(armies: [...start.armies, second]),
        map,
        'p2',
      );
      final to = {
        for (final a in after.armies)
          if (a.ownerId == 'p2') destinationOf(a, map),
      };
      expect(to, {'C', 'B'}); // Midvale, then Northwood (70.7 km)
    });

    test('a weakly held enemy city is attacked', () {
      // Midvale: Westmark's, 1,000 men. 1,000 × 1.25 × hills, × 1.5, is far
      // below 10,000.
      final after = botOrders(give(game(), 'C', 1000), map, 'p2');
      expect(destinationOf(eastArmy(after), map), 'C');
    });

    test('a strongly held one is not', () {
      var state = game();
      for (final id in ['B', 'C', 'D']) {
        state = give(state, id, 20000);
      }
      // Westmark itself: its 10,000-man army, × 1.25, × 1.5 > 10,000.
      final after = botOrders(state, map, 'p2');
      expect(eastArmy(after).moving, isFalse);
    });

    test('not through a strongly held city on the way', () {
      // Westmark (A) left empty, but every way there crosses a city of
      // 20,000 men.
      var state = game();
      state = state.copyWith(armies: [eastArmy(state)]);
      for (final id in ['B', 'C', 'D']) {
        state = give(state, id, 20000);
      }
      expect(defenceOf(state, map, 'A', 'p2'), 0);
      final after = botOrders(state, map, 'p2');
      expect(eastArmy(after).moving, isFalse);
    });

    test('through a weakly held one, it goes', () {
      // Midvale (C) holds 100 men: the 1st Army takes it, the 2nd goes on
      // through it to the empty Westmark.
      var state = game();
      final second = eastArmy(state).copyWith(id: 'army-3', name: '2nd Army');
      state = state.copyWith(armies: [eastArmy(state), second]);
      state = give(give(give(state, 'B', 20000), 'C', 100), 'D', 20000);
      final after = botOrders(state, map, 'p2');
      final to = [for (final a in after.armies) destinationOf(a, map)];
      expect(to, ['C', 'A']);
    });

    test('a tired army rests first', () {
      final start = game();
      final tired = start.copyWith(
        armies: [start.armies[0], eastArmy(start).copyWith(morale: 40)],
      );
      expect(eastArmy(botOrders(tired, map, 'p2')).moving, isFalse);
    });

    test('an army in a battle gets no order', () {
      final start = game(garrison: 10000);
      final state = startBattles(
        start.copyWith(
          armies: [start.armies[0].enterCity('E'), eastArmy(start)],
        ),
      );
      expect(state.battles, isNotEmpty);
      final after = botOrders(state, map, 'p2');
      expect(eastArmy(after).moving, isFalse);
      // Nor is an army raised from a city under attack.
      expect(after.provinces['E']!.garrison, {'infantry': 10000});
    });
  });

  group('raise', () {
    test('a big garrison reinforces the idle army in the city', () {
      final after = botOrders(game(garrison: 10000), map, 'p2');
      expect(eastArmy(after).units, {'infantry': 18000});
      expect(after.provinces['E']!.garrison, {'infantry': 2000}); // reserve
      expect(eastArmy(after).moving, isTrue); // then it sets out
    });

    test('with no army there, it raises one', () {
      final start = game(garrison: 10000);
      final state = start.copyWith(armies: [start.armies[0]]);
      final after = botOrders(state, map, 'p2');
      final raised = after.armies.singleWhere((a) => a.ownerId == 'p2');
      expect(raised.name, '1st Army');
      expect(raised.units, {'infantry': 8000});
      expect(after.provinces['E']!.garrison, {'infantry': 2000});
    });

    test('a small garrison stays', () {
      final after = botOrders(game(garrison: 1999), map, 'p2');
      expect(after.provinces['E']!.garrison, {'infantry': 1999});
    });
  });

  group('defend', () {
    /// [state] with Westmark's 1st Army marching on Eastholm (by Midvale).
    GameState attacked(GameState state) =>
        orderMove(state, map, 'p1', 'army-1', 'E');

    test('citiesAhead: the cities on its route, in order', () {
      final army = attacked(game()).armies.first;
      expect(citiesAhead(army, map), ['C', 'E']);
      expect(citiesAhead(army.withStop(10), map), ['C']); // stops on r7
      expect(citiesAhead(game().armies.first, map), isEmpty);
    });

    test('threatsTo: what marches on a city its garrison cannot hold', () {
      expect(threatsTo(attacked(game()), map, 'p2'), {'E': 10000});
      // 20,000 men × 1.25 hold it.
      expect(threatsTo(attacked(game(garrison: 20000)), map, 'p2'), isEmpty);
    });

    test('an army in a threatened city stays', () {
      final after = botOrders(attacked(game()), map, 'p2');
      expect(eastArmy(after).moving, isFalse);
    });

    test('the nearest idle army comes to help', () {
      // Eastholm's army in Northwood, its capital empty and attacked.
      final start = attacked(game());
      final state = start.copyWith(
        armies: [start.armies[0], eastArmy(start).enterCity('B')],
      );
      final after = botOrders(state, map, 'p2');
      expect(destinationOf(eastArmy(after), map), 'E');
    });

    test('a well-held city needs no help: the army expands', () {
      // A beaten attacker (10,000 men at morale 10: worth 1,000) against a
      // garrison of 1,000 (worth 1,250).
      final start = attacked(game(garrison: 1000));
      final state = start.copyWith(
        armies: [start.armies[0].copyWith(morale: 10), eastArmy(start)],
      );
      expect(threatsTo(state, map, 'p2'), isEmpty);
      expect(eastArmy(botOrders(state, map, 'p2')).moving, isTrue);
    });

    test('raising under threat: the bigger army stays home', () {
      // 20,000 in the garrison hold, but the raise step first moves 16,000
      // into the army: Eastholm is threatened again, and the army stays.
      final after = botOrders(attacked(game(garrison: 20000)), map, 'p2');
      expect(eastArmy(after).units, {'infantry': 26000});
      expect(eastArmy(after).moving, isFalse);
    });
  });

  group('build', () {
    /// [state] with Eastholm's stock at [amount] of every resource.
    GameState withStock(GameState state, double amount) => state.copyWith(
      stocks: {
        ...state.stocks,
        'p2': {for (final r in Resource.values) r: amount},
      },
    );

    /// [state] with Southfen (D) given to Eastholm, with [buildings].
    GameState withSouthfen(
      GameState state, {
      Set<Building> buildings = const {},
      Set<Building> damaged = const {},
    }) => state.copyWith(
      provinces: {
        ...state.provinces,
        'D': ProvinceState(
          ownerId: 'p2',
          buildings: buildings,
          damaged: damaged,
        ),
      },
    );

    Construction? building(GameState state, String id) =>
        state.provinces[id]!.construction;

    test('an office where there is none, a fortress in the capital', () {
      final after = botOrders(
        withStock(withSouthfen(game()), 100000),
        map,
        'p2',
      );
      expect(building(after, 'D')?.building, Building.recruitmentOffice);
      expect(building(after, 'E')?.building, Building.fortress);
    });

    /// [state] with a level 1 fortress in Eastholm's capital.
    GameState fortified(GameState state) => state.copyWith(
      provinces: {
        ...state.provinces,
        'E': state.provinces['E']!.copyWith(
          levels: {...state.provinces['E']!.levels, Building.fortress: 1},
        ),
      },
    );

    test('after the fortress, a factory in the capital', () {
      final after = botOrders(withStock(fortified(game()), 100000), map, 'p2');
      expect(building(after, 'E')?.building, Building.factory);
    });

    test('it keeps two days of upkeep after building', () {
      // After the factory (20k / 20k) the upkeep is 300 money and 450
      // materials a day (office 50 / 50, fortress 50 / 200, factory
      // 200 / 200): 2 days need 900 materials left.
      final short = botOrders(withStock(fortified(game()), 20500), map, 'p2');
      expect(building(short, 'E'), isNull);
      final enough = botOrders(withStock(fortified(game()), 21000), map, 'p2');
      expect(building(enough, 'E')?.building, Building.factory);
    });

    test('nothing it cannot pay for', () {
      final after = botOrders(withStock(withSouthfen(game()), 1000), map, 'p2');
      expect(building(after, 'D'), isNull);
      expect(building(after, 'E'), isNull);
    });

    test('a damaged office is repaired first', () {
      // Enough for the repair (2.5k each) only.
      final state = withStock(
        withSouthfen(
          game(),
          buildings: {Building.recruitmentOffice, Building.market},
          damaged: {Building.recruitmentOffice, Building.market},
        ),
        3000,
      );
      final after = botOrders(state, map, 'p2');
      final c = building(after, 'D')!;
      expect(c.building, Building.recruitmentOffice);
      expect(c.repair, isTrue);
    });

    test('food falling: a farm where it adds the most', () {
      // A 40k army eats more than Eastholm (18k) and Southfen make.
      final start = withStock(withSouthfen(game()), 100000);
      final hungry = start.copyWith(
        armies: [
          for (final a in start.armies)
            a.ownerId == 'p2' ? a.copyWith(units: {'infantry': 40000}) : a,
        ],
      );
      final after = botOrders(hungry, map, 'p2');
      // Eastholm (the capital, × 3) makes the most food.
      expect(building(after, 'E')?.building, Building.farm);
    });

    test('short of materials: a mine or sawmill where it adds the most', () {
      // Eastholm (E, plains, the capital) and Midvale (C, hills), both
      // with an office. A sawmill in E adds 1,800 a day, a mine in C 2,400.
      GameState holding(double stock) {
        final start = withStock(game(), stock);
        return start.copyWith(
          provinces: {
            ...start.provinces,
            for (final id in ['C', 'E'])
              id: ProvinceState(
                ownerId: 'p2',
                buildings: {Building.recruitmentOffice},
                morale: 100,
              ),
          },
        );
      }

      final after = botOrders(holding(15000), map, 'p2');
      expect(building(after, 'C')?.building, Building.mine);
      final rich = botOrders(holding(100000), map, 'p2');
      expect(building(rich, 'C')?.building, isNot(Building.mine));
    });

    /// Eastholm holds E (with [capital]'s buildings), C and D, all with
    /// offices, and [stations]; its stock is at [stock].
    GameState railways({
      Set<Building> capital = const {Building.fortress, Building.factory},
      Set<String> stations = const {},
      double stock = 100000,
    }) {
      final start = withStock(game(), stock);
      return withRoadControl(
        start.copyWith(
          provinces: {
            ...start.provinces,
            for (final id in ['C', 'D', 'E'])
              id: ProvinceState(
                ownerId: 'p2',
                buildings: {
                  Building.recruitmentOffice,
                  if (id == 'E') ...capital,
                  if (stations.contains(id)) Building.railwayStation,
                },
              ),
          },
        ),
        map,
      );
    }

    test('a station once the capital has its fortress and factory', () {
      // C, D and E are joined two by two: a tie, so the capital.
      final after = botOrders(railways(), map, 'p2');
      expect(building(after, 'E')?.building, Building.railwayStation);
      final before = botOrders(
        railways(capital: {Building.fortress}),
        map,
        'p2',
      );
      expect(building(before, 'E')?.building, Building.factory);
      expect(building(before, 'C'), isNull);
    });

    test('the next one where roads are still without a station', () {
      // Only C–D is left: one end of it.
      final after = botOrders(railways(stations: {'E'}), map, 'p2');
      expect(building(after, 'C')?.building, Building.railwayStation);
      expect(building(after, 'D'), isNull);
      // None where the railway is whole already.
      final r5 = map.road('r5');
      final laid = railways(stations: {'E'}).copyWith(
        railways: {
          'r5': Railway(working: [KmSpan(0, r5.length)]),
        },
      );
      expect(building(botOrders(laid, map, 'p2'), 'C'), isNull);
    });

    test('stations pause when short, or under threat, then work again', () {
      bool paused(GameState s) => s.provinces['E']!.railwaysPaused;
      final working = railways(stations: {'E'});
      expect(paused(botOrders(working, map, 'p2')), isFalse);
      final short = botOrders(
        railways(stations: {'E'}, stock: 10000),
        map,
        'p2',
      );
      expect(paused(short), isTrue);
      expect(paused(botOrders(withStock(short, 100000), map, 'p2')), isFalse);
      final attacked = orderMove(working, map, 'p1', 'army-1', 'C');
      expect(threatsTo(attacked, map, 'p2'), isNotEmpty);
      expect(paused(botOrders(attacked, map, 'p2')), isTrue);
    });
  });

  test('left alone, a bot lays its railways and stays solvent', () {
    var state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E', isBot: true),
      ],
      start: DateTime.utc(1914, 6, 1),
      extraOwners: {'B': 'p1', 'D': 'p2'},
      cityGarrison: 1000,
      startingGuns: 50,
    );
    var unpaid = 0;
    for (var day = 0; day < 30; day++) {
      state = advanceWithBots(state, map, const Duration(days: 1));
      if (buildingsUnpaid(state, 'p2')) unpaid++;
    }
    expect(unpaid, 0);
    expect(state.railways, isNotEmpty);
    expect(map.roads.where((r) => railwayWhole(state, r)), isNotEmpty);
  });

  group('arm', () {
    /// [game] with Eastholm's army holding [guns] guns and [materials] in
    /// its stock.
    GameState armed({required int guns, double materials = 100000}) {
      final state = game();
      return state.copyWith(
        armies: [
          for (final a in state.armies)
            a.id == 'army-2' ? a.copyWith(guns: guns) : a,
        ],
        stocks: {
          ...state.stocks,
          'p2': {...state.stocks['p2']!, Resource.materials: materials},
        },
      );
    }

    test('gun targets: 5 per 1,000 men; the capital makes what lacks', () {
      final after = botOrders(armed(guns: 20), map, 'p2');
      expect(eastArmy(after).targetGuns, 50); // 10k men
      expect(after.provinces['E']!.targetGuns, 30); // 50 − 20
    });

    test('fire at will; only return fire when short of shells', () {
      expect(
        eastArmy(botOrders(armed(guns: 20), map, 'p2')).fireMode,
        FireMode.atWill,
      );
      // A day of shells for 20 guns: 2,000 materials.
      expect(
        eastArmy(botOrders(armed(guns: 20, materials: 1000), map, 'p2'))
            .fireMode,
        FireMode.returnFire,
      );
    });
  });

  group('when', () {
    DateTime at(int hour, [int minute = 0]) =>
        DateTime.utc(1914, 6, 1, hour, minute);

    test('botsDue: a 6-hour mark in [from, to)', () {
      expect(botsDue(at(0), at(0, 1)), isTrue); // the match's first frame
      expect(botsDue(at(0, 1), at(5, 59)), isFalse);
      expect(botsDue(at(5, 59), at(6)), isFalse); // 06:00 not yet included
      expect(botsDue(at(6), at(6, 1)), isTrue);
      expect(botsDue(at(17), at(19)), isTrue); // 18:00
    });

    test('runBots: only bot players give orders', () {
      final after = runBots(game(), map);
      expect(after.armies.firstWhere((a) => a.ownerId == 'p1').moving, isFalse);
      expect(eastArmy(after).moving, isTrue);
    });

    test('firstBotTime: the mark at or after a time', () {
      expect(firstBotTime(at(0)), at(0));
      expect(firstBotTime(at(0, 1)), at(6));
      expect(firstBotTime(at(17, 59)), at(18));
    });

    test('advanceWithBots: like stopping at each bot time by hand', () {
      const six = Duration(hours: 6);
      // 20 hours from 00:00: bots at 00:00, 06:00, 12:00 and 18:00.
      var byHand = runBots(game(), map);
      for (var i = 0; i < 3; i++) {
        byHand = runBots(advance(byHand, map, six), map);
      }
      byHand = advance(byHand, map, const Duration(hours: 2));
      final once = advanceWithBots(game(), map, const Duration(hours: 20));
      expect(once.gameTime, at(20));
      expect(gameStateToJson(once), gameStateToJson(byHand));

      // Ending on a mark: that one is for the next tick.
      var twelve = runBots(game(), map);
      twelve = advance(runBots(advance(twelve, map, six), map), map, six);
      expect(
        gameStateToJson(
          advanceWithBots(game(), map, const Duration(hours: 12)),
        ),
        gameStateToJson(twelve),
      );

      // Two ticks, cut anywhere, make the same match as one.
      final first = advanceWithBots(game(), map, const Duration(hours: 7));
      expect(
        gameStateToJson(advanceWithBots(first, map, const Duration(hours: 13))),
        gameStateToJson(once),
      );
    });
  });

  test('defenceOf: men × morale, with the city bonus if owned', () {
    final state = game(garrison: 10000);
    expect(defenceOf(state, map, 'C', 'p2'), 0); // neutral and empty
    // Eastholm against Westmark: 10,000 garrison + 10,000 army, × 1.25.
    expect(defenceOf(state, map, 'E', 'p1'), 25000);
  });
}
