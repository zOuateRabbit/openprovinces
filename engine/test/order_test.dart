import 'dart:convert';

import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// Westmark (p1) in A, Eastholm (p2) in E.
  GameState game() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    cityGarrison: 1000,
  );

  /// One order of every kind.
  const every = <Order>[
    MarchOrder('army-1', 'E'),
    MarchToOrder('army-1', 'r1', 2.5),
    AddStopOrder('army-1', Waypoint.city('C')),
    AddStopOrder('army-1', Waypoint.onRoad('r2', 1.25)),
    StopOrder('army-1'),
    BombardOrder('army-1', BombardTarget(armyId: 'army-2', provinceId: 'E'), 6),
    BombardOrder('army-1', BombardTarget(provinceId: 'C'), 4.5),
    FireModeOrder('army-1', FireMode.returnFire),
    ForcedMarchOrder('army-1', true),
    RaiseArmyOrder('A', 500),
    ReinforceOrder('army-1', 200),
    LeaveGarrisonOrder('army-1', 300),
    MergeOrder(['army-1', 'army-3']),
    GatherOrder(['army-1', 'army-3'], Waypoint.onRoad('r7', 4.5)),
    SplitOrder('army-1', 400, 2),
    TroopTargetOrder('army-1', 8000),
    TroopTargetOrder('army-1', null),
    ArmyGunTargetOrder('army-1', 20),
    ArmyGunTargetOrder('army-1', null),
    CityGunTargetOrder('A', 10),
    TakeGunsOrder('army-1', 5),
    LeaveGunsOrder('army-1', 5),
    BuildOrder('A', Building.factory),
    CancelBuildOrder('A', 0),
    RushOrder('A', Rush.finish),
    PauseRecruitmentOrder('A', true),
    PauseRailwaysOrder('A', true),
    ConvertTrackOrder('A', true),
  ];

  test('every kind reads back from JSON the same', () {
    expect(every.map((o) => o.kind).toSet(), hasLength(24));
    for (final order in every) {
      final back = Order.fromJson(
        jsonDecode(jsonEncode(order.toJson())) as Map<String, dynamic>,
      );
      expect(back.runtimeType, order.runtimeType);
      expect(back.toJson(), order.toJson(), reason: order.kind);
    }
  });

  test('applying an order is calling its rule', () {
    final s = game();
    void same(Order order, GameState byRule) => expect(
      gameStateToJson(order.apply(s, map, 'p1')),
      gameStateToJson(byRule),
      reason: order.kind,
    );
    same(
      const MarchOrder('army-1', 'E'),
      orderMove(s, map, 'p1', 'army-1', 'E'),
    );
    same(const RaiseArmyOrder('A', 500), raiseArmy(s, 'p1', 'A', 500));
    same(
      const FireModeOrder('army-1', FireMode.hold),
      setFireMode(s, 'p1', 'army-1', FireMode.hold),
    );
    same(
      const BuildOrder('A', Building.factory),
      orderBuild(s, 'p1', 'A', Building.factory),
    );
    same(
      const PauseRecruitmentOrder('A', true),
      setRecruitmentPaused(s, 'p1', 'A', true),
    );
  });

  test("an order not allowed throws, like its rule: another's army", () {
    expect(
      () => const MarchOrder('army-1', 'E').apply(game(), map, 'p2'),
      throwsA(anyOf(isA<StateError>(), isA<ArgumentError>())),
    );
  });

  test('bad JSON: a FormatException', () {
    Order read(Map<String, dynamic> json) => Order.fromJson(json);
    expect(() => read({'kind': 'fly'}), throwsFormatException);
    expect(() => read({'kind': 'march'}), throwsFormatException);
    expect(
      () => read({'kind': 'build', 'provinceId': 'A', 'building': 'castle'}),
      throwsFormatException,
    );
  });
}
