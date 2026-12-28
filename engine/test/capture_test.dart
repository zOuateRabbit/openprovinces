import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game: Westmark (p1) owns A and B, Eastholm (p2) owns E and D,
  /// Midvale (C) is neutral. Each capital has a garrison and one army.
  GameState game() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    extraOwners: {'B': 'p1', 'D': 'p2'},
  );

  /// Westmark's army sent to [destination], then [days] of advance, one
  /// story hour at a time, as the game really runs (recruitment happens
  /// along the way, not all at the end).
  GameState sendWest(String destination, int days) {
    var state = orderMove(game(), map, 'p1', 'army-1', destination);
    for (var h = 0; h < days * 24; h++) {
      state = advance(state, map, const Duration(hours: 1));
    }
    return state;
  }

  test('a neutral province is taken, with low morale', () {
    final midvale = sendWest('C', 1).provinces['C']!; // 15 km: 14h24
    expect(midvale.ownerId, 'p1');
    expect(midvale.previousOwnerId, isNull);
    // Taken at capturedMorale, then drifting up (see morale_test).
    expect(midvale.morale, inInclusiveRange(capturedMorale, 30));
  });

  test('a neutral province passed through on the way is taken', () {
    // Westmark -> Southfen: r2 then r5, through Midvale.
    final state = sendWest('D', 5);
    expect(state.provinces['C']!.ownerId, 'p1');
  });

  test('an enemy province with a garrison is not taken on entering', () {
    // A battle decides that one (see battle_test).
    final state = game();
    final withGarrison = state.copyWith(
      provinces: {
        ...state.provinces,
        'D': state.provinces['D']!.copyWith(garrison: {'infantry': 300}),
      },
    );
    final army = state.armies[0].enterCity('D');
    final after = captureIfFree(withGarrison, army, 'D');
    expect(after.provinces['D']!.ownerId, 'p2');
  });

  test('an enemy province with no garrison and no army is taken', () {
    final state = game();
    final army = state.armies[0].enterCity('D'); // Southfen: no garrison yet
    final after = captureIfFree(state, army, 'D').provinces['D']!;
    expect(after.ownerId, 'p1');
    expect(after.previousOwnerId, 'p2');
    expect(after.recruitment, 0);
  });

  test('entering an own province changes nothing', () {
    final northwood = sendWest('B', 1).provinces['B']!; // 21.2 km: 0.85 days
    expect(northwood.ownerId, 'p1');
    expect(northwood.previousOwnerId, isNull);
    expect(northwood.isHome, isTrue);
  });

  test('a province with an enemy army standing in it is not taken', () {
    // Eastholm's army (and garrison) stand in Eastholm.
    final state = sendWest('E', 2); // 30 km: 1.2 days, then a battle
    expect(state.armies[0].provinceId, 'E'); // arrived
    expect(state.provinces['E']!.ownerId, 'p2');
  });
}
