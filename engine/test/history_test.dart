import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game: Westmark (p1) owns A and B, Eastholm (p2) owns E.
  GameState game() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    extraOwners: {'B': 'p1'},
  );

  PlayerDay row(GameState state, String playerId, int index) =>
      state.history.where((d) => d.playerId == playerId).elementAt(index);

  test('a new game starts with a snapshot of every player', () {
    final state = game();
    expect(state.history, hasLength(2));
    final west = row(state, 'p1', 0);
    expect(west.time, DateTime.utc(1914, 6, 1));
    expect(west.provinces, 2);
    expect(west.armyMen, troopCount(state.armies[0].units));
    expect(
      west.garrisonMen,
      troopCount(state.provinces['A']!.garrison) +
          troopCount(state.provinces['B']!.garrison),
    );
    expect(west.stock[Resource.money], state.stockOf('p1', Resource.money));
  });

  test('then one at each story midnight', () {
    final state = advance(game(), map, const Duration(days: 3, hours: 5));
    final times = {for (final d in state.history) d.time};
    expect(times, {
      DateTime.utc(1914, 6, 1),
      DateTime.utc(1914, 6, 2),
      DateTime.utc(1914, 6, 3),
      DateTime.utc(1914, 6, 4),
    });
    expect(state.history, hasLength(8)); // 4 moments × 2 players
  });

  test('the numbers follow the match: recruits fill the garrisons', () {
    final state = advance(game(), map, const Duration(days: 1));
    expect(
      row(state, 'p1', 1).garrisonMen,
      greaterThan(row(state, 'p1', 0).garrisonMen),
    );
  });

  test('a player who lost everything shows at 0', () {
    var state = game();
    state = state.copyWith(
      armies: [
        for (final a in state.armies)
          if (a.ownerId != 'p2') a,
      ],
      provinces: {
        for (final MapEntry(:key, :value) in state.provinces.entries)
          key: value.ownerId == 'p2'
              ? value.takenBy(ownerId: null, previousOwnerId: 'p2', morale: 50)
              : value,
      },
    );
    final east = takeSnapshot(state, state.gameTime).history.last;
    expect(east.playerId, 'p2');
    expect(east.provinces, 0);
    expect(east.armyMen, 0);
    expect(east.garrisonMen, 0);
  });
}
