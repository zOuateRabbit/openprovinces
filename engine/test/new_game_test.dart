import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();
  final start = DateTime.utc(1914, 6, 1);
  const players = [
    Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
    Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
  ];

  GameState game() => newGame(
    map: map,
    players: players,
    start: start,
    extraOwners: {'B': 'p1', 'D': 'p2'},
  );

  test(
    'capitals and extra provinces get their owners, the rest is neutral',
    () {
      final provinces = game().provinces;
      expect(provinces['A']!.ownerId, 'p1');
      expect(provinces['B']!.ownerId, 'p1');
      expect(provinces['E']!.ownerId, 'p2');
      expect(provinces['D']!.ownerId, 'p2');
      expect(provinces['C']!.ownerId, isNull);
    },
  );

  test('one army per player, in its capital, not moving', () {
    final armies = game().armies;
    expect(armies, hasLength(2));
    expect(armies[0].ownerId, 'p1');
    expect(armies[0].provinceId, 'A');
    expect(armies[0].units, {'infantry': 10000});
    expect(armies[0].roadId, isNull);
    expect(armies[0].moving, isFalse);
    expect(armies[1].provinceId, 'E');
  });

  test('only capitals start with a garrison', () {
    final provinces = game().provinces;
    expect(provinces['A']!.garrison, {'infantry': 10000});
    expect(provinces['E']!.garrison, {'infantry': 10000});
    expect(provinces['B']!.garrison, isEmpty);
    expect(provinces['C']!.garrison, isEmpty);
  });

  test('starts at the given date, on the given map', () {
    final state = game();
    expect(state.gameTime, start);
    expect(state.mapId, 'test-5');
  });

  test('an unknown province throws', () {
    expect(
      () => newGame(
        map: map,
        players: players,
        start: start,
        extraOwners: {'Z': 'p1'},
      ),
      throwsArgumentError,
    );
  });
}
