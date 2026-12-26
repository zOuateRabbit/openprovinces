import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A new game: Westmark (p1) owns A and B, Eastholm (p2) owns E and D,
  /// Midvale (C) is neutral. Each capital has one army.
  GameState game() => newGame(
    map: map,
    players: const [
      Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
      Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
    ],
    start: DateTime.utc(1914, 6, 1),
    extraOwners: {'B': 'p1', 'D': 'p2'},
  );

  /// Westmark's army sent to [destination], then [days] of advance.
  GameState sendWest(String destination, int days) {
    final ordered = orderMove(game(), map, 'p1', 'army-1', destination);
    return advance(ordered, map, Duration(days: days));
  }

  test('a neutral province is taken, with low morale', () {
    final midvale = sendWest('C', 3).provinces['C']!; // 50 km: 2 days
    expect(midvale.ownerId, 'p1');
    expect(midvale.previousOwnerId, isNull);
    expect(midvale.morale, capturedMorale);
  });

  test('provinces passed through are taken too, enemy ones included', () {
    // Westmark -> Southfen: r2 then r5, through Midvale. 100 km: 4 days.
    final state = sendWest('D', 5);
    expect(state.provinces['C']!.ownerId, 'p1');
    expect(state.provinces['D']!.ownerId, 'p1');
    expect(state.provinces['D']!.previousOwnerId, 'p2');
  });

  test('entering an own province changes nothing', () {
    final northwood = sendWest('B', 4).provinces['B']!; // 70.7 km: 2.8 days
    expect(northwood.ownerId, 'p1');
    expect(northwood.morale, 100);
  });

  test('a province with an enemy army standing in it is not taken', () {
    // Eastholm's army stands in Eastholm.
    final state = sendWest('E', 5);
    expect(state.armies[0].provinceId, 'E'); // arrived
    expect(state.provinces['E']!.ownerId, 'p2');
  });
}
