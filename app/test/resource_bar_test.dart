import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/bombard_dialog.dart';
import 'package:openprovinces/game/building_status.dart';
import 'package:openprovinces/game/event_toasts.dart';
import 'package:openprovinces/game/events_list.dart';
import 'package:openprovinces/game/resource_bar.dart';
import 'package:openprovinces/map/details.dart' show formatMen;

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

  group('shellsOutlook', () {
    // Westmark makes 5,950 materials a day net; its army with 100 guns
    // would fire 10,000 a day of shells: -4,050 a day, and once the stock
    // is empty the income pays 5,950 / 10,000 of them.
    GameState armed({required double materials, int guns = 100}) =>
        game().copyWith(
          armies: [
            for (final a in game().armies)
              a.ownerId == 'p1' ? a.copyWith(guns: guns) : a,
          ],
          stocks: {
            ...game().stocks,
            'p1': {...game().stocks['p1']!, Resource.materials: materials},
          },
        );
    List<Army> gunnersOf(GameState s) =>
        s.armies.where((a) => a.ownerId == 'p1').toList();

    test('enough: nothing to say', () {
      final s = armed(materials: 0, guns: 50); // 5,000 a day: paid
      final outlook = shellsOutlook(s, map, 'p1', gunnersOf(s));
      expect(outlook, enoughShells);
      expect(shellsNote(outlook), '');
    });

    test('falling: days left, then the strength the income pays', () {
      final s = armed(materials: 12150);
      final outlook = shellsOutlook(s, map, 'p1', gunnersOf(s));
      expect(outlook.share, 1);
      expect(outlook.days, closeTo(3, 1e-9));
      expect(outlook.after, closeTo(0.595, 1e-9));
      expect(shellsNote(outlook), 'shells for ~3 days, then 60 %');
    });

    test('empty: weaker now', () {
      final s = armed(materials: 0);
      final outlook = shellsOutlook(s, map, 'p1', gunnersOf(s));
      expect(outlook.share, closeTo(0.595, 1e-9));
      expect(shellsNote(outlook), 'no shells: 60 %');
    });

    test('guns already firing are not counted twice', () {
      final s = armed(materials: 12150);
      final army = gunnersOf(s).single;
      final firing = s.copyWith(
        barrages: [
          Barrage(
            armyId: army.id,
            ownerId: 'p1',
            armyName: army.name,
            targetArmyId: null,
            provinceId: 'C',
            targetOwnerId: neutralSide,
            startedAt: s.gameTime,
            stepStartedAt: s.gameTime,
            km: 5,
            loss: 10,
          ),
        ],
      );
      expect(shellsOutlook(firing, map, 'p1', [army]).days, closeTo(3, 1e-9));
    });

    testWidgets('the Bombard dialog: the warning, the damage lowered', (
      tester,
    ) async {
      final army = gunnersOf(armed(materials: 0)).single;
      const outlook = (share: 0.5, days: 0.0, after: 0.5);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BombardDialog(
              targetName: 'Midvale',
              gunners: [army],
              initialKm: 0,
              shells: outlook,
            ),
          ),
        ),
      );
      final full = rangeDamageAt(army.guns, army.morale, 0);
      expect(
        find.textContaining('~${formatMen((full / 2).round())} men a day'),
        findsOneWidget,
      );
      expect(find.text('Short of materials: no shells: 50 %.'), findsOneWidget);
    });

    test('shellsNote: under a day, one day', () {
      expect(
        shellsNote((share: 1, days: 0.4, after: 0.2)),
        'shells for under a day, then 20 %',
      );
      expect(
        shellsNote((share: 1, days: 1.2, after: 0)),
        'shells for ~1 day, then 0 %',
      );
    });
  });
}
