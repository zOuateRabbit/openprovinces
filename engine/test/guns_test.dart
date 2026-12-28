import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();
  final start = DateTime.utc(1914, 6, 1);

  /// Westmark (p1) owns A (capital) and B (Northwood), with a factory at
  /// [factory] in B (0: none). Stocks: 30.6k money, 28.8k materials.
  GameState game({int factory = 1}) {
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: start,
      extraOwners: {'B': 'p1'},
    );
    if (factory == 0) return state;
    return state.copyWith(
      provinces: {
        ...state.provinces,
        'B': state.provinces['B']!.copyWith(
          levels: {Building.factory: factory},
        ),
      },
    );
  }

  test('a batch is paid at once, and its guns join the city when done', () {
    final ordered = orderGuns(game(), 'p1', 'B', 4);
    expect(ordered.stockOf('p1', Resource.money), closeTo(30600 - 8000, 1e-6));
    expect(
      ordered.stockOf('p1', Resource.materials),
      closeTo(28800 - 12000, 1e-6),
    );
    final batch = ordered.provinces['B']!.gunBatch!;
    expect(batch.guns, 4);
    expect(batch.readyAt, start.add(const Duration(days: 2))); // 4 × 12 h

    final half = advance(ordered, map, const Duration(days: 1));
    expect(gunProgress(half, 'B'), closeTo(0.5, 1e-9));
    expect(half.provinces['B']!.guns, 0);

    final done = advance(half, map, const Duration(days: 1));
    expect(done.provinces['B']!.guns, 4);
    expect(done.provinces['B']!.gunBatch, isNull);
    final event = done.events.whereType<GunsMade>().single;
    expect(event.guns, 4);
    expect(event.time, batch.readyAt);
  });

  test('a higher level factory makes them faster: ×1, ×1.5, ×1.75', () {
    expect(factorySpeed(1), 1);
    expect(factorySpeed(2), 1.5);
    expect(factorySpeed(3), 1.75);
    expect(gunsTime(game(factory: 2), 'B', 3), const Duration(days: 1));
  });

  test('orders queue behind the batch, and wait for the stock', () {
    var state = orderGuns(game(), 'p1', 'B', 2); // 4k / 6k
    state = orderGuns(state, 'p1', 'B', 1);
    expect(state.provinces['B']!.gunQueue, [1]);
    expect(state.stockOf('p1', Resource.money), closeTo(30600 - 4000, 1e-6));

    // Done after a day: the next starts at once.
    state = advance(state, map, const Duration(days: 1));
    expect(state.provinces['B']!.guns, 2);
    expect(state.provinces['B']!.gunBatch!.guns, 1);
    expect(state.provinces['B']!.gunQueue, isEmpty);

    // Too poor: it waits in the queue, unpaid; cancelling it costs nothing.
    final poor = orderGuns(game(), 'p1', 'B', 100); // 200k money
    expect(poor.provinces['B']!.gunBatch, isNull);
    expect(poor.provinces['B']!.gunQueue, [100]);
    final cancelled = cancelGuns(poor, 'p1', 'B', 0);
    expect(cancelled.provinces['B']!.gunQueue, isEmpty);
    expect(cancelled.stockOf('p1', Resource.money), 30600);
  });

  test('why not: not yours, no working factory, fewer than 1', () {
    expect(gunProblem(game(), 'p1', 'E', 1), 'Not your province');
    expect(gunProblem(game(factory: 0), 'p1', 'B', 1), 'No working factory');
    expect(gunProblem(game(), 'p1', 'B', 0), 'At least 1 gun');
    expect(gunProblem(game(), 'p1', 'B', 1), isNull);
    expect(() => orderGuns(game(), 'p1', 'E', 1), throwsStateError);
  });

  test('a capture: half the guns change hands; batch and orders lost', () {
    var state = orderGuns(game(), 'p1', 'B', 1);
    state = orderGuns(state, 'p1', 'B', 1);
    state = state.copyWith(
      provinces: {
        ...state.provinces,
        'B': state.provinces['B']!.copyWith(guns: 5),
      },
    );
    final east = state.armies.firstWhere((a) => a.ownerId == 'p2');
    final taken = captureIfFree(
      state,
      east.enterCity('B'),
      'B',
    ).provinces['B']!;
    expect(taken.guns, 2); // half of 5, rounded down
    expect(taken.gunBatch, isNull);
    expect(taken.gunQueue, isEmpty);
    expect(taken.works(Building.factory), isFalse); // damaged
  });
}
