import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game with only the armies given: Westmark (p1) owns A and B,
  /// Eastholm (p2) owns E and D.
  GameState game(List<Army> armies) => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    extraOwners: {'B': 'p1', 'D': 'p2'},
  ).copyWith(armies: armies);

  /// An army of [ownerId]'s on r7 (Midvale–Eastholm), [progress] of the
  /// way from [from], dug in [dugIn].
  Army onR7(
    String id,
    String ownerId,
    String from, {
    double progress = 0.5,
    bool moving = false,
    double dugIn = 0,
  }) => Army(
    id: id,
    name: 'Army $id',
    ownerId: ownerId,
    units: const {'infantry': 10000},
    provinceId: from,
    roadId: 'r7',
    progress: progress,
    moving: moving,
    dugIn: dugIn,
  );

  Army army(GameState state, String id) =>
      state.armies.firstWhere((a) => a.id == id);

  test('standing still on a road, an army digs in over 2 days', () {
    var state = game([onR7('w', 'p1', 'C')]);
    state = digIn(state, const Duration(hours: 24));
    expect(army(state, 'w').dugIn, closeTo(0.5, 1e-9));
    expect(trenchCover(army(state, 'w')), closeTo(1.25, 1e-9));
    state = digIn(state, const Duration(hours: 36));
    expect(army(state, 'w').dugIn, 1); // no further
    expect(trenchCover(army(state, 'w')), 1.5);
  });

  test('marching, or in a city, it has no trenches', () {
    final state = digIn(
      game([
        onR7('m', 'p1', 'C', moving: true, dugIn: 0.8),
        onR7('w', 'p1', 'C', dugIn: 0.8).enterCity('C'),
      ]),
      const Duration(hours: 1),
    );
    expect(army(state, 'm').dugIn, 0);
    expect(army(state, 'w').dugIn, 0);
    // Entering a city or taking a road starts it again from 0.
    expect(onR7('x', 'p1', 'C', dugIn: 1).enterCity('C').dugIn, 0);
    expect(onR7('x', 'p1', 'C', dugIn: 1).startRoad('r7', const []).dugIn, 0);
  });

  test('advance digs: an army stopped on a road', () {
    final state = advance(
      game([onR7('w', 'p1', 'C')]),
      map,
      const Duration(hours: 12),
    );
    expect(army(state, 'w').dugIn, closeTo(0.25, 1e-9));
  });

  test('its trenches cover it from range fire', () {
    final state = game([onR7('e', 'p2', 'E', dugIn: 1)]);
    final target = targetsFrom(
      state,
      map,
      positionOf(army(state, 'e'), map),
      'p1',
      height: 0,
    ).firstWhere((t) => t.armyId == 'e');
    expect(target.cover, 1.5);
  });

  test('dug in, it fights harder when attacked', () {
    /// Eastholm's losses after Westmark's army, standing halfway along
    /// r7 and dug in [dugIn], is attacked by Eastholm's marching from E.
    int eastLost(double dugIn) {
      var state = game([
        onR7('w', 'p1', 'C', dugIn: dugIn),
        onR7('e', 'p2', 'E', progress: 0, moving: true),
      ]);
      // They meet after some 4 h; 8 h of battle after that.
      for (var h = 0; h < 12; h++) {
        state = advance(state, map, const Duration(hours: 1));
      }
      final battle = [
        ...state.battles,
        for (final f in state.finishedBattles) f.battle,
      ].single;
      expect(battle.roadId, 'r7');
      return battle.lossesTotal['p2']!;
    }

    expect(eastLost(1), greaterThan(eastLost(0) * 1.1));
  });
}
