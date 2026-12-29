import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openprovinces/game/building_status.dart';
import 'package:openprovinces/game/event_toasts.dart';
import 'package:openprovinces/game/events_list.dart';
import 'package:openprovinces/game/resource_bar.dart';

void main() {
  late GameMap map;

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  test('formatAmount and formatChange: short, with a sign', () {
    expect(formatAmount(59400), '59.4k');
    expect(formatAmount(850.9), '850'); // what is really in stock
    expect(formatChange(9800), '+9.8k');
    expect(formatChange(-1200), '-1.2k');
    expect(formatChange(0), '+0');
  });

  GameState game() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
  );

  test('netPerDay: production, minus the armies, buildings and guns', () {
    // Westmark's capital: 18k food, 6k materials, 9k money; its 10k army
    // eats 10k food; its recruitment office costs 50 money, 50 materials.
    expect(netPerDay(game(), map, 'p1'), {
      Resource.money: 8950,
      Resource.food: 8000,
      Resource.materials: 5950,
    });
  });

  test('perDayParts: production first, then each cost not 0', () {
    final state = game().copyWith(
      armies: [
        for (final a in game().armies)
          a.ownerId == 'p1' ? a.copyWith(guns: 50) : a,
      ],
    );
    String lines(Resource r) => [
      for (final p in perDayParts(state, map, 'p1')[r]!)
        '${p.label} ${p.amount}',
    ].join(', ');
    expect(
      lines(Resource.money),
      'Production 9000.0, Buildings -50.0, '
      'Guns -1000.0',
    );
    expect(lines(Resource.food), 'Production 18000.0, Armies -10000.0');
    // No guns firing: no shells.
    expect(lines(Resource.materials), 'Production 6000.0, Buildings -50.0');
    expect(upkeepWarnings(state, 'p1'), isEmpty);
  });

  test('upkeepWarnings: buildings stopped; short of shells', () {
    final poor = game().copyWith(
      stocks: {
        ...game().stocks,
        'p1': {Resource.money: 0, Resource.food: 0, Resource.materials: 0},
      },
    );
    final unpaid = payUpkeep(poor, const Duration(hours: 1));
    expect(upkeepWarnings(unpaid, 'p1'), ['Buildings stopped: upkeep unpaid']);
    // Unpaid: the buildings take nothing.
    expect(netPerDay(unpaid, map, 'p1')[Resource.money], 9000);
    // The office: stopped, still built; an event and a toast for its owner.
    expect(
      buildingStatus(unpaid, 'A', Building.recruitmentOffice),
      BuildingStatus.unpaid,
    );
    final stopped = unpaid.events.whereType<BuildingsStopped>().single;
    expect(
      eventText(unpaid, map, stopped),
      "Westmark's buildings stopped: upkeep unpaid",
    );
    expect(toastWorthy(stopped, 'p1'), isTrue);
    expect(toastWorthy(stopped, 'p2'), isFalse);
    expect(
      eventText(unpaid, map, BuildingsRestarted(unpaid.gameTime, 'A', 'p1')),
      "Westmark's buildings work again",
    );

    final firing = game().copyWith(
      barrages: [
        Barrage(
          armyId: 'army-1',
          ownerId: 'p1',
          armyName: '1st Army',
          targetArmyId: null,
          provinceId: 'C',
          targetOwnerId: neutralSide,
          startedAt: game().gameTime,
          stepStartedAt: game().gameTime,
          km: 5,
          loss: 10,
          shells: 0.4,
        ),
      ],
    );
    expect(upkeepWarnings(firing, 'p1'), [
      'Short of shells: guns fire at 40 %',
    ]);
  });
}
